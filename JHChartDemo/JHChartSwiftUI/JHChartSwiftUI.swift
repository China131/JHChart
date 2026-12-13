import SwiftUI
import UIKit
#if SWIFT_PACKAGE || canImport(JHChart)
import JHChart
#endif

/// Hosts SwiftUI content in a standard overlay or reusable tooltip.
@available(iOS 13.0, *)
@MainActor
public final class JHChartHostingView<Content: View>: UIView {
    private let host: UIHostingController<Content>

    /// Create one hosting controller and keep it for the lifetime of this view.
    public init(@ViewBuilder content: () -> Content) {
        host = UIHostingController(rootView: content())
        super.init(frame: .zero)
        backgroundColor = .clear
        host.view.backgroundColor = .clear
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
    }

    /// Hosting views require a SwiftUI builder.
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(content:)") }

    /// Reconfigure the view when a chart provider hands it back for reuse.
    public func update(@ViewBuilder content: () -> Content) {
        host.rootView = content()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    /// Follow the chart's view controller and remove containment when leaving the window.
    public override func didMoveToWindow() {
        super.didMoveToWindow()
        var responder: UIResponder? = window == nil ? nil : superview
        while let current = responder, !(current is UIViewController) { responder = current.next }
        let parent = responder as? UIViewController
        if host.parent !== parent {
            if host.parent != nil {
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
            if let parent = parent {
                parent.addChild(host)
                addSubview(host.view)
                host.didMove(toParent: parent)
            }
        }
    }

    /// Measure SwiftUI with the space available to this chart.
    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        host.sizeThatFits(in: size)
    }

    /// Tell UIKit to request a new measurement after reuse.
    public override var intrinsicContentSize: CGSize {
        sizeThatFits(CGSize(width: 10_000, height: 10_000))
    }

    /// Render in offscreen charts too, where no parent controller is available.
    public override func layoutSubviews() {
        super.layoutSubviews()
        if host.view.superview !== self { addSubview(host.view) }
        host.view.frame = bounds
    }
}

@available(iOS 13.0, *)
@MainActor
public extension JHChart {
    /// Pin SwiftUI content to a corner, edge or center of the visible chart.
    @discardableResult
    func addOverlay<Content: View>(position: JHChartPosition,
                                   @ViewBuilder content: () -> Content) -> JHChartOverlay {
        addOverlayView(JHChartHostingView(content: content), position: position)
    }

    /// Track an original input mark across pan, zoom and resubmission.
    @discardableResult
    func addOverlay<Content: View>(at index: UInt, secondaryIndex: UInt = UInt(NSNotFound),
                                   @ViewBuilder content: () -> Content) -> JHChartOverlay {
        addOverlayView(JHChartHostingView(content: content), at: index, secondaryIndex: secondaryIndex)
    }
}

/// A data-driven SwiftUI host for any JHChart subclass. Keep gesture state when unrelated SwiftUI values change.
@available(iOS 13.0, *)
@MainActor
public struct JHChartView<Chart: JHChart, Input: Equatable>: UIViewRepresentable {
    private let input: Input
    private let make: () -> Chart
    private let bind: (Chart) -> Void
    private let update: (Chart, Input) -> Void
    private let cleanup: (Chart) -> Void

    /// Use the values themselves, or an inexpensive revision for large data sets. Include styles that change in the input.
    /// Set durable styling in make, refresh callbacks in bind, and assign data in update. The host calls showAnimation().
    public init(_ input: Input,
                make: @escaping () -> Chart,
                bind: @escaping (Chart) -> Void = { _ in },
                cleanup: @escaping (Chart) -> Void = { _ in },
                update: @escaping (Chart, Input) -> Void) {
        self.input = input
        self.make = make
        self.bind = bind
        self.update = update
        self.cleanup = cleanup
    }

    /// Store state on the actual UIKit instance's coordinator, independent of ephemeral SwiftUI view values.
    public final class Coordinator {
        fileprivate var submitted: Input?
        fileprivate var cleanup: ((Chart) -> Void)?
    }

    /// Start with no submitted values, including when the first input is an empty collection.
    public func makeCoordinator() -> Coordinator { Coordinator() }

    /// Build and style the chart only once per SwiftUI identity.
    public func makeUIView(context: Context) -> Chart { make() }

    /// Rebind closures each pass. Only a changed data revision invalidates the plotted samples.
    public func updateUIView(_ chart: Chart, context: Context) {
        let coordinator = context.coordinator
        coordinator.cleanup = cleanup
        bind(chart)
        if let previous = coordinator.submitted, previous == input { return }
        coordinator.submitted = input
        update(chart, input)
        chart.showAnimation()
    }

    /// Disconnect caller-owned subscriptions when SwiftUI removes the chart.
    public static func dismantleUIView(_ chart: Chart, coordinator: Coordinator) {
        coordinator.cleanup?(chart)
        coordinator.cleanup = nil
        coordinator.submitted = nil
    }
}

@available(iOS 13.0, *)
@MainActor
public extension JHChartView where Chart == JHLineChart, Input == [Double] {
    /// Plot a single series with a numeric X domain and send selections by original index.
    init(line values: [Double], configure: @escaping (JHLineChart) -> Void = { _ in },
         onSelect: ((Int, Double) -> Void)? = nil) {
        self.init(values, make: {
            let chart = JHLineChart(frame: .zero)
            // Let the containing SwiftUI card provide its background in both appearances.
            chart.backgroundColor = .clear
            chart.xAndYNumberColor = .label
            chart.xAndYLineColor = .secondaryLabel
            chart.animationDuration = 0
            chart.enablesViewportInteraction = true
            chart.hasPoint = false
            chart.showPointDescription = false
            chart.showValueLeadingLine = false
            configure(chart)
            return chart
        }, bind: { chart in
            if let onSelect = onSelect {
                chart.selectionHandler = { _, _, index, value in onSelect(Int(index), value) }
            } else {
                chart.selectionHandler = nil
            }
        }, cleanup: { $0.selectionHandler = nil }) { chart, samples in
            chart.xValues = samples.indices.map { NSNumber(value: $0) }
            chart.valueArr = [samples.map { NSNumber(value: $0) }]
        }
    }
}

@available(iOS 13.0, *)
@MainActor
public extension JHChartView where Chart == JHColumnChart, Input == [Double] {
    /// Build a sequence of individual bars. Negative readings extend below zero.
    init(bars values: [Double], configure: @escaping (JHColumnChart) -> Void = { _ in }) {
        self.init(values, make: {
            let chart = JHColumnChart(frame: .zero)
            chart.animationDuration = 0
            chart.usesSignedVerticalScale = true
            configure(chart)
            return chart
        }) { chart, samples in
            chart.valueArr = samples.map { [NSNumber(value: $0)] }
        }
    }
}

@available(iOS 13.0, *)
@MainActor
public extension JHChartView where Chart == JHPieChart, Input == [Double] {
    /// Plot the nonnegative shares of a total.
    init(pie values: [Double], configure: @escaping (JHPieChart) -> Void = { _ in }) {
        self.init(values, make: {
            let chart = JHPieChart(frame: .zero)
            chart.animationDuration = 0
            configure(chart)
            return chart
        }) { chart, samples in
            chart.valueArr = samples.map { NSNumber(value: $0) }
        }
    }
}

@available(iOS 13.0, *)
@MainActor
public extension JHChartView where Chart == JHRadialBarChart, Input == [Double] {
    /// Plot complete, concentric progress tracks, with one target per track if configured.
    init(rings values: [Double], configure: @escaping (JHRadialBarChart) -> Void = { _ in }) {
        self.init(values, make: {
            let chart = JHRadialBarChart(frame: .zero)
            chart.animationDuration = 0
            chart.fullCircle = true
            chart.roundedEnds = true
            configure(chart)
            return chart
        }) { chart, samples in
            chart.values = samples.map { NSNumber(value: $0) }
        }
    }
}
