import UIKit
import SwiftUI
import DGCharts

/// Match all adapters to a single fixed-size UIKit host and bitmap. Keep image inspection outside timing.
@MainActor final class Trial {
    let parent: UIViewController
    let library: String
    let kind: String
    let n: Int
    let frame = CGRect(x: 0, y: 0, width: 390, height: 300)
    let input: [Series]
    var view: UIView?
    var swiftHost: UIViewController?
    let hosted: Bool
    let context: CGContext
    let save: Bool

    /// Prepare the shared input and render destination outside all samples.
    init(_ parent: UIViewController, _ library: String, _ kind: String, _ n: Int, _ save: Bool) {
        self.parent = parent
        self.library = library
        self.kind = kind
        self.n = n
        self.save = save
        hosted = CommandLine.arguments.contains("--swiftui")
        #if !JH_SWIFTUI
        precondition(!hosted, "This revision has no SwiftUI chart presets")
        #endif
        let noisy = ["scatter","bubble","pie","donut","bar","hbar","stack","radar","noisy","sampled","candle","ohlc",
                     "signed","symbols","barValues","allmarks"].contains(kind)
        input = (0...1).map { Series(count: n, seed: $0, noisy: noisy) }
        let scale = CommandLine.arguments.contains("--export") ? 2 : Int(UIScreen.main.scale)
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        context = CGContext(data: nil, width: 390*scale, height: 300*scale, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: format)!
        context.translateBy(x: 0, y: CGFloat(300*scale))
        context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
    }

    /// Remove views and controllers between first-paint samples.
    func clear() {
        swiftHost?.willMove(toParent: nil)
        view?.removeFromSuperview()
        swiftHost?.removeFromParent()
        swiftHost = nil
        view = nil
    }

    /// Apply identical containment, safe-area and update behavior to each SwiftUI implementation.
    func host<Body: View>(_ body: Body) -> UIView {
        if let controller = swiftHost as? UIHostingController<Body> {
            controller.rootView = body
            return controller.view
        }
        let controller = UIHostingController(rootView: body)
        controller.safeAreaRegions = []
        parent.addChild(controller)
        swiftHost = controller
        return controller.view
    }

    /// Preserve the existing host when refreshing. Rebuild only when the library lacks a working updater.
    func submit(_ index: Int) {
        let data = input[index]
        let current: UIView
        switch library {
        case "DG":
            current = DG.submit(kind,data.values,frame,view)
        case "SU":
            current = host(PeerBody(kind: kind, values: data.values, labels: data.labels))
        #if JH_SWIFTUI
        case "JH" where hosted:
            current = host(HostedChart(kind: kind, values: data.values))
        #endif
        default:
            current = PeerSubmit(library,kind,frame,data.boxed,data.labels,view)
        }
        if view !== current {
            view?.removeFromSuperview()
            view = current
            current.frame = frame
            // PNRadarChart clears its backing store in drawRect. Composite it over the same white host.
            if library == "PN" && kind == "radar" {
                current.backgroundColor = .clear
                current.isOpaque = false
            } else {
                current.backgroundColor = .white
            }
            parent.view.addSubview(current)
            swiftHost?.didMove(toParent: parent)
        }
    }

    /// Force deferred UIKit drawing for every backing layer, including scroll views.
    func display(_ layer: CALayer) {
        layer.displayIfNeeded()
        if let children = layer.sublayers { for child in children { display(child) } }
    }

    /// Count retained geometry separately from render latency.
    func count(_ layer: CALayer) -> Int {
        1 + (layer.sublayers ?? []).reduce(0) { $0 + count($1) }
    }

    /// Verify color coverage and output changes. Save the two source frames as optional PNG evidence.
    func check(_ operation: String, _ index: Int) -> (Int,Int,UInt64) {
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        var ink = 0, chroma = 0
        var hash: UInt64 = 14695981039346656037
        let stride = context.bytesPerRow, width = context.width
        for y in 0..<context.height {
          for x in 0..<width {
            let i = y*stride + x*4
            let b = pixels[i], g = pixels[i+1], r = pixels[i+2]
            let low = min(r,g,b)
            if low < 242 { ink += 1 }
            if max(r,g,b) - low > 18 { chroma += 1 }
            hash = (hash ^ UInt64(r) ^ (UInt64(g) << 8) ^ (UInt64(b) << 16)) &* 1099511628211
          }
        }
        if save && index == 0, let image = context.makeImage() {
            let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let url = folder.appendingPathComponent("\(library)-\(kind)-\(n)-\(operation).png")
            try! UIImage(cgImage: image).pngData()!.write(to: url)
        }
        return (ink,chroma,hash)
    }

    /// Include user and kernel time, in milliseconds, for all process threads.
    func usage() -> (Double,Int) {
        var ru = rusage()
        getrusage(RUSAGE_SELF, &ru)
        let seconds = ru.ru_utime.tv_sec + ru.ru_stime.tv_sec
        let micros = ru.ru_utime.tv_usec + ru.ru_stime.tv_usec
        return (Double(seconds)*1000 + Double(micros)/1000,Int(ru.ru_maxrss))
    }

    /// Time submission, deferred display and image composition separately. Never count PNG encoding.
    func measure(_ operation: String, _ iteration: Int, _ change: () -> Void) async {
        let cpu = usage().0
        let start = CACurrentMediaTime()
        change()
        let chart = view!
        chart.layoutIfNeeded()
        if library == "PN" && kind == "scatter" {
            // PN dispatches the point loop to the main queue. Wait for real point layers.
            while (chart.layer.sublayers?.count ?? 0) < n {
                precondition(CACurrentMediaTime()-start < 30, "Scatter submission timed out")
                await Task.yield()
            }
        }
        // Commit pending backing stores for every adapter before reading model layers.
        CATransaction.flush()
        if swiftHost != nil {
            // Resolve SwiftUI onAppear state before taking the rendered bitmap.
            await Task.yield()
            chart.layoutIfNeeded()
        }
        let submitted = CACurrentMediaTime()
        display(chart.layer)
        let displayed = CACurrentMediaTime()
        context.setFillColor(UIColor.white.cgColor)
        context.fill(frame)
        chart.layer.render(in: context)
        context.flush()
        let finished = CACurrentMediaTime()
        let after = usage()
        guard iteration >= 0 else { return }
        let (ink,chroma,hash) = check(operation,iteration)
        let total = (finished-start)*1000
        let fields = [library,kind,String(n),operation,String(iteration)]
        let numbers = [(submitted-start)*1000,(displayed-submitted)*1000,(finished-displayed)*1000,total,after.0-cpu]
        let metrics = numbers.map { String(format: "%.5f", $0) }
        let rest = [String(count(chart.layer)),String(after.1),String(ink),String(chroma),String(hash)]
        print("PEER," + (fields + metrics + rest).joined(separator: ","))
        fflush(stdout)
    }

    /// Cold instances, alternating inputs on the same chart and a retained redraw of the same data.
    func run(_ repeats: Int) async {
        defer { clear() }
        for i in -3..<repeats {
            clear()
            await measure("first",i) { submit(0) }
            await Task.yield()
        }
        for i in -4..<repeats {
            await measure("update",i) { submit(1 - (i & 1)) }
            await Task.yield()
        }
        for i in -3..<repeats {
            await measure("redraw",i) { view!.setNeedsDisplay() }
        }
        if kind == "interactive" { await interactions(repeats) }
    }

    /// Pan a fixed quarter of the series and select points within the visible domain.
    func interactions(_ repeats: Int) async {
        let dg = view as? LineChartView
        dg?.zoomToCenter(scaleX: 4, scaleY: 1)
        var offset = 0.0
        for i in -3..<repeats {
            offset = Double((i+3)%16) * 0.04
            await measure("pan",i) {
                if let dg { dg.moveViewToX(offset * Double(n-1)) }
                else { PeerViewport(view!,offset,offset+0.25) }
            }
        }
        for i in -3..<repeats {
            let x = round((offset+0.02+Double((i+3)%16)*0.013)*Double(n-1))
            await measure("select",i) {
                if let dg { dg.highlightValue(x:x,dataSetIndex:0,callDelegate:false) }
                else { precondition(PeerSelect(view!,x)) }
            }
        }
    }
}

/// Standalone simulator-only process. Each invocation runs one or more explicit matrix entries.
@main final class BenchApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    /// Run after UIKit has installed the root view, with animations disabled for all libraries.
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let parent = UIViewController()
        let window = UIWindow(frame: UIScreen.main.bounds)
        self.window = window
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = parent
        window.makeKeyAndVisible()
        UIView.setAnimationsEnabled(false)
        Task { @MainActor in
            let args = CommandLine.arguments
            guard let flag = args.firstIndex(of: "--cases") else { exit(2) }
            let repeats = Int(args[flag+1])!
            let save = args.contains("--png")
            for name in args.dropFirst(flag+2) where !name.hasPrefix("--") {
                let parts = name.split(separator: ":").map(String.init)
                guard parts.count == 3, let count = Int(parts[2]) else { continue }
                print("BEGIN,\(name)")
                fflush(stdout)
                let trial = Trial(parent,parts[0],parts[1],count,save)
                if args.contains("--live") { await trial.runLive(repeats) }
                else { await trial.run(repeats) }
            }
            print("END-PEER")
            fflush(stdout)
            exit(0)
        }
        return true
    }
}
