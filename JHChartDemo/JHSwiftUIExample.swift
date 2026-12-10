import SwiftUI

@available(iOS 13.0, *)
@objc(JHSwiftUIExample)
final class JHSwiftUIExample: NSObject {
    /// Wraps the SwiftUI example for the UIKit demo catalog.
    @objc static func makeController() -> UIViewController {
        UIHostingController(rootView: TrendExample())
    }
}

@available(iOS 13.0, *)
private struct TrendExample: View {
    @State private var batch = 0
    @State private var selection = "Touch and hold a sample to read its value."

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button("Change data") {
                batch = (batch + 1) % 3
                selection = "Touch and hold a sample to read its value."
            }
            TrendChart(batch: batch) { index, value in
                selection = "Sample \(index + 1): \(String(format: "%.1f", value))"
            }
            .frame(height: 300)
            Text(selection)
                .font(.footnote)
            Spacer(minLength: 0)
        }
        .padding()
    }
}

@available(iOS 13.0, *)
private struct TrendChart: UIViewRepresentable {
    var batch: Int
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
        chart.contentInsets = UIEdgeInsets(top: 16, left: 42, bottom: 32, right: 16)
        chart.chartTitle = "Request latency"
        chart.chartAccessibilityXTitle = "Time"
        chart.chartAccessibilityYTitle = "Milliseconds"
        chart.chartAccessibilitySeriesNames = ["Latency"]
        return chart
    }

    /// Synchronizes state and selection without refreshing for unrelated SwiftUI updates.
    func updateUIView(_ chart: JHLineChart, context: Context) {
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
