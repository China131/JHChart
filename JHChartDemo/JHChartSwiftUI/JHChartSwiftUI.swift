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
