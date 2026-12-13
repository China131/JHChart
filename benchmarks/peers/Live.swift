import UIKit

/// Drive the same public update APIs from the display clock, without capturing a bitmap on each tick.
@MainActor private final class RefreshLoop: NSObject {
    struct Frame {
        let interval, submit, cpu, target: Double
    }

    private let trial: Trial
    private let count: Int
    private var completion: CheckedContinuation<Void, Never>?
    private var frames = [Frame]()
    private var index = -8
    private var previousStamp = 0.0, previousSubmit = 0.0, previousCPU = 0.0

    /// Reserve the rows before starting the clock so formatting and allocation stay out of the sample.
    init(_ trial: Trial, frames: Int) {
        self.trial = trial
        count = frames
        super.init()
        self.frames.reserveCapacity(frames)
    }

    /// Request 60 callbacks per second and wait one extra callback to measure the last update's interval.
    func collect() async -> [Frame] {
        await withCheckedContinuation { continuation in
            completion = continuation
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFramesPerSecond = 60
            link.add(to: .main, forMode: .common)
        }
        return frames
    }

    /// Pair every completed update with the following display-link interval and process CPU delta.
    @objc private func tick(_ link: CADisplayLink) {
        let cpu = trial.usage().0
        if index > 0 {
            frames.append(Frame(interval: (link.timestamp - previousStamp) * 1000, submit: previousSubmit,
                                cpu: cpu - previousCPU, target: (link.targetTimestamp - link.timestamp) * 1000))
        }
        if index == count {
            link.invalidate()
            completion?.resume()
            completion = nil
            return
        }
        previousStamp = link.timestamp
        previousCPU = cpu
        let start = CACurrentMediaTime()
        trial.submit(1 - (index & 1))
        trial.view!.layoutIfNeeded()
        CATransaction.flush()
        previousSubmit = (CACurrentMediaTime() - start) * 1000
        index += 1
    }
}

extension Trial {
    /// Validate the initial, changed and restored images, then confirm that the loop finishes on the right frame.
    func runLive(_ frames: Int) async {
        precondition(frames > 0 && frames.isMultiple(of: 2))
        defer { clear() }
        for i in -1..<2 {
            clear()
            await measure("first", i) { submit(0) }
            await Task.yield()
        }
        for i in 0..<2 {
            await measure("update", i) { submit(1 - i) }
            await Task.yield()
        }
        let rows = await RefreshLoop(self, frames: frames).collect()
        for i in 0..<2 {
            await measure("redraw", i) { view!.setNeedsDisplay() }
        }
        for (i, frame) in rows.enumerated() {
            let readings = [frame.interval,frame.submit,frame.cpu,frame.target].map { String(format: "%.5f", $0) }
            print("LIVE," + ([library,kind,String(n),String(i)] + readings).joined(separator: ","))
        }
        fflush(stdout)
    }
}
