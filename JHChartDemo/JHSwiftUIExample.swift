import SwiftUI

@available(iOS 13.0, *)
@objc(JHSwiftUIExample)
final class JHSwiftUIExample: NSObject {
    /// Wraps the SwiftUI example for the UIKit demo catalog.
    @objc static func makeController() -> UIViewController {
        let controller = UIHostingController(rootView: TrendExample())
        controller.overrideUserInterfaceStyle = .light
        return controller
    }

    #if targetEnvironment(simulator)
    /// Lets the gallery render the card without a simulator status bar or home indicator inset.
    @available(iOS 16.4, *)
    @objc(ignoreSafeAreaForExport:)
    static func ignoreSafeArea(forExport controller: UIViewController) {
        (controller as? UIHostingController<TrendExample>)?.safeAreaRegions = []
    }
    #endif
}

@available(iOS 13.0, *)
private struct TrendExample: View {
    @State private var batch = 0
    @State private var debugEnabled = false
    @State private var selection = "Touch and hold a sample to read its value."

    /// Presents the live chart and its controls in the same card used in the gallery.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Request latency")
                    .font(.system(size: 23, weight: .bold))
                    .accessibility(addTraits: .isHeader)
                Text("500 irregular samples · milliseconds")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color(red: 0.28, green: 0.35, blue: 0.45))
                Divider()
                TrendChart(batch: batch, debugEnabled: debugEnabled) { index, value in
                    selection = "Sample \(index + 1): \(String(format: "%.1f", value))"
                }
                .frame(height: 216)
                Text(selection)
                    .font(.footnote)
                    .foregroundColor(Color(red: 0.28, green: 0.35, blue: 0.45))
                Button("Change data") {
                    batch = (batch + 1) % 3
                    selection = "Touch and hold a sample to read its value."
                }
                .contextMenu {
                    Button(debugEnabled ? "Disable debug logging" : "Enable debug logging") {
                        debugEnabled.toggle()
                    }
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color(red: 0.27, green: 0.33, blue: 0.79))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.blue.opacity(0.15)))
            Spacer(minLength: 0)
        }
        .foregroundColor(Color(red: 0.09, green: 0.14, blue: 0.23))
        .padding(14)
        .background(Color(red: 0.90, green: 0.94, blue: 0.99).edgesIgnoringSafeArea(.all))
    }
}

@available(iOS 13.0, *)
private struct TrendChart: UIViewRepresentable {
    var batch: Int
    var debugEnabled: Bool
    var selected: (UInt, Double) -> Void

    final class Coordinator {
        var currentBatch: Int?
    }

    /// Tracks which data set the UIKit view has already rendered.
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    /// Builds the view once and configures its visual and accessibility settings.
    func makeUIView(context: Context) -> JHLineChart {
        let chart = JHLineChart(frame: .zero)
        chart.animationDuration = 0
        chart.enablesViewportInteraction = true
        chart.hasPoint = false
        chart.showPointDescription = false
        chart.showValueLeadingLine = false
        chart.contentInsets = UIEdgeInsets(top: 12, left: 34, bottom: 28, right: 16)
        let indigo = UIColor(red: 0.27, green: 0.33, blue: 0.79, alpha: 1)
        chart.valueLineColorArr = [indigo]
        chart.contentFill = true
        chart.contentFillColorArr = [indigo.withAlphaComponent(0.19)]
        chart.xAndYLineColor = UIColor(red: 0.81, green: 0.84, blue: 0.90, alpha: 1)
        chart.showYLevelLine = true
        chart.animationPathWidth = 2.2
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        chart.xDateFormatter = formatter
        chart.chartTitle = "Request latency"
        chart.chartAccessibilityXTitle = "Time"
        chart.chartAccessibilityYTitle = "Milliseconds"
        chart.chartAccessibilitySeriesNames = ["Latency"]
        let marker = chart.addOverlay(at: 219, secondaryIndex: 0) {
            Text("Deploy")
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .foregroundColor(.white)
                .background(Capsule().fill(Color(red: 0.03, green: 0.46, blue: 0.41)))
        }
        marker.offset = CGPoint(x: 0, y: -29)
        return chart
    }

    /// Synchronizes state and selection without refreshing for unrelated SwiftUI updates.
    func updateUIView(_ chart: JHLineChart, context: Context) {
        chart.debugEnabled = debugEnabled
        chart.selectionHandler = { _, _, index, value in
            selected(index, value)
        }
        guard context.coordinator.currentBatch != batch else { return }
        context.coordinator.currentBatch = batch
        let beginning = Date(timeIntervalSince1970: 1_735_689_600)
        chart.xValues = (0..<500).map { index in
            beginning.addingTimeInterval(Double(index * 60 + index * index % 45))
        }
        chart.xLineDataArr = []
        let samples: [NSNumber] = (0..<500).map { index in
            let phase = Double(index + batch * 15) / 11.0
            let latency = 25.0 + sin(phase) * 8.0 + Double(index % 11)
            return NSNumber(value: latency)
        }
        chart.valueArr = [samples]
        chart.chartAccessibilitySummary = "Five hundred irregularly spaced latency samples."
        chart.showAnimation()
    }

    /// Disconnects state updates when SwiftUI removes the view.
    static func dismantleUIView(_ chart: JHLineChart, coordinator: Coordinator) {
        chart.selectionHandler = nil
    }
}
