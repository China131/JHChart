#if JH_SWIFTUI
import SwiftUI
import JHChart

/// Exercise the public SwiftUI presets with unboxed input, including their conversion to UIKit models.
@MainActor struct HostedChart: View {
    let kind: String
    let values: [Double]

    /// Match the preset plots to the same 390-point container and suppress optional decoration.
    var body: some View {
        let colors: [UIColor] = [.systemBlue, .systemOrange, .systemGreen]
        Group {
            switch kind {
            case "bar":
                JHChartView(bars: values) { chart in
                    let step = 386 / CGFloat(values.count + 1)
                    chart.needXandYLine = false
                    chart.showsValueLabels = false
                    chart.columnWidth = step * 0.7
                    chart.typeSpace = step * 0.3
                    chart.columnBGcolorsArr = colors
                }
            case "pie":
                JHChartView(pie: values) { chart in
                    chart.showDescripotion = false
                    chart.startAngleDegrees = -90
                    chart.colorArr = values.indices.map { colors[$0 % colors.count] }
                }
            case "rings":
                JHChartView(rings: values) { chart in
                    chart.contentInsets = .zero
                    chart.ringWidth = 10
                    chart.ringSpacing = 5
                    chart.palette = colors
                }
            default:
                JHChartView(line: values, configure: { chart in
                    chart.enablesViewportInteraction = false
                    chart.showsAxes = false
                    chart.showYLevelLine = false
                    chart.yLineDataArr = [0,20,40,60,80,100]
                    chart.lineWidth = 2
                    chart.animationPathWidth = 2
                    chart.pathCurve = kind == "curve"
                    chart.contentFill = kind == "area"
                    chart.valueLineColorArr = colors
                    chart.contentFillColorArr = [UIColor.systemBlue.withAlphaComponent(0.3)]
                })
            }
        }
        .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }
}
#endif
