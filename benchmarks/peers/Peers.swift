import UIKit
import SwiftUI
import DGCharts
import SwiftUICharts

/// Prepare identical numeric input before the timed region. Each library builds its own chart model.
struct Series {
    let values: [Double]
    let boxed: [NSNumber]
    let labels: [String]

    /// Generate two repeatable waveforms for alternating updates.
    init(count: Int, seed: Int, noisy: Bool) {
        var points = [Double]()
        points.reserveCapacity(count)
        for i in 0..<count {
            let t = Double(i) / Double(count - 1)
            let shift = Double(seed) * 0.71
            let noise = Double((i &* 7919 &+ seed &* 1543) % 101) / 100 - 0.5
            let wave = sin(t * 32 + shift) * 22 + cos(t * 13 - shift) * 12
            points.append(50 + wave + (noisy ? noise * 24 : 0))
        }
        values = points
        boxed = points.map(NSNumber.init(value:))
        labels = (0..<count).map { String($0) }
    }
}

/// Use the public SwiftUI view hierarchy, including the chart's own selection and accessibility machinery.
struct PeerBody: View {
    let kind: String
    let values: [Double]
    let labels: [String]

    /// Set straight vs curved interpolation explicitly. Leave the performance mode off for full detail.
    private func line(_ ys: [Double], _ color: Color) -> some View {
        LineChart().chartData(ys).chartLineAnimation(false)
            .chartLineStyle(kind == "curve" ? .curved : .straight)
            .chartLineWidth(2).chartLineMarks(kind == "points")
            .chartLineBackground(kind == "area" ? ColorGradient(color.opacity(0.3)) : nil)
            .chartStyle(ChartStyle(backgroundColor: .white, foregroundColor: ColorGradient(color)))
            .chartPerformance(kind == "sampled" ? .automatic(threshold: 1200, maxPoints: 1200, simplifyLineStyle: true) : .none)
    }

    /// Use a single transaction to suppress implicit spring and delayed entrance animations.
    var body: some View {
        Group {
            switch kind {
            case "bar": BarChart().chartData(values).chartStyle(ChartStyle(backgroundColor: .white, foregroundColor: ColorGradient(.blue)))
            case "pie": PieChart().chartData(values)
            case "rings": RingsChart().chartData(values)
            case "multi": ZStack { line(values, .blue); line(values.reversed(), .orange) }
            case "mixed":
                ZStack {
                    BarChart().chartData(values).chartStyle(ChartStyle(backgroundColor: .white, foregroundColor: ColorGradient(.blue)))
                    line(values.reversed(), .orange)
                }
            case "axes":
                AxisLabels { ChartGrid { line(values, .blue) }.chartGridLines(horizontal: 5, vertical: 5) }
                    .chartXAxisLabels(labels)
            default: line(values, .blue)
            }
        }
        .chartYRange(0...100)
        .chartStyle(ChartStyle(backgroundColor: .white, foregroundColor: [ColorGradient(.blue), ColorGradient(.orange), ColorGradient(.green)]))
        .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }
}

/// Apply the public DGCharts APIs with the same data and visible marks as the other adapters.
@MainActor enum DG {
    static let colors: [UIColor] = [.systemBlue, .systemOrange, .systemGreen]

    /// Place one mark at every source X value, keeping line widths and markers consistent.
    static func lines(_ values: [Double], _ kind: String) -> LineChartData {
        let sets = (0..<(kind == "multi" ? 2 : 1)).map { s -> LineChartDataSet in
            let reversed = s == 1 || kind == "mixed" || kind == "allmarks"
            let ys = reversed ? Array(values.reversed()) : values
            let set = LineChartDataSet(entries: ys.enumerated().map { ChartDataEntry(x: Double($0.offset), y: $0.element) })
            let color = colors[reversed ? 1 : s]
            set.setColor(color)
            set.lineWidth = kind == "allmarks" ? 1.8 : 2
            set.drawCirclesEnabled = kind == "points" || kind == "allmarks"
            set.circleRadius = kind == "allmarks" ? 2.3 : 3
            set.setCircleColor(color)
            set.drawCircleHoleEnabled = false
            set.fillColor = colors[s]
            set.fillAlpha = 0.3
            set.drawFilledEnabled = kind == "area"
            set.mode = kind == "curve" ? .cubicBezier : kind == "step" ? .stepped : .linear
            if kind == "dash" { set.lineDashLengths = [6, 3] }
            return set
        }
        return LineChartData(dataSets: sets)
    }

    /// Share the same reverse-order second series in positive and signed stacks.
    static func bars(_ values: [Double], _ kind: String) -> BarChartData {
        let entries = values.enumerated().map { i, value -> BarChartDataEntry in
            if kind == "stack" || kind == "signed" {
                let second = values[values.count-1-i]
                return BarChartDataEntry(x: Double(i), yValues: [value, kind == "signed" ? -second : second])
            }
            return BarChartDataEntry(x: Double(i), y: value)
        }
        let set = BarChartDataSet(entries: entries)
        set.colors = kind == "stack" || kind == "signed" ? Array(colors.prefix(2)) : [colors[0]]
        let data = BarChartData(dataSet: set)
        data.barWidth = kind == "allmarks" ? 0.72 : 0.7
        return data
    }

    /// Build candles identically for the standalone price chart and the five-series plot.
    static func candles(_ v: [Double], showBody: Bool) -> CandleChartData {
        let entries = v.enumerated().map { i, y -> CandleChartDataEntry in
            let open = v[max(0, i-1)]
            return CandleChartDataEntry(x: Double(i), shadowH: max(open,y)+2, shadowL: min(open,y)-2, open: open, close: y)
        }
        let set = CandleChartDataSet(entries: entries)
        set.showCandleBar = showBody
        set.increasingFilled = true
        set.increasingColor = UIColor(red: 0.12, green: 0.58, blue: 0.40, alpha: 1)
        set.decreasingColor = UIColor(red: 0.79, green: 0.26, blue: 0.24, alpha: 1)
        set.neutralColor = .darkGray
        set.shadowColorSameAsCandle = true
        set.shadowWidth = 1.1
        set.barSpace = 0.17
        return CandleChartData(dataSet: set)
    }

    /// Match the 8 pt maximum bubble radius and area encoding at every density.
    /// DGCharts expresses an unnormalized diameter in horizontal axis units.
    static func bubbles(_ values: [Double], in chart: BarLineChartViewBase, combined: Bool) -> BubbleChartData {
        let left: CGFloat = 28
        let right: CGFloat = combined ? 18 : 28
        let top: CGFloat = combined ? 18 : 28
        let span = CGFloat(values.count - (combined ? 0 : 1))
        let maximum = values.max()!
        // Both renderers reserve space for the outer half of the first and last bubbles.
        chart.clipDataToContentEnabled = false
        chart.xAxis.axisMinimum = combined ? -0.5 : 0
        chart.xAxis.axisMaximum = Double(values.count) - (combined ? 0.5 : 1)
        chart.leftAxis.axisMinimum = 0
        chart.leftAxis.axisMaximum = maximum + (combined ? 2 : 0)
        chart.setViewPortOffsets(left: left, top: top, right: right, bottom: 18)
        let diameter = 16 * span / (chart.bounds.width - left - right)
        let entries = values.enumerated().map { index, value in
            let area = values[values.count - 1 - index] / maximum
            return BubbleChartDataEntry(x: Double(index), y: value * (combined ? 0.75 : 1),
                                        size: diameter * CGFloat(sqrt(area)))
        }
        let set = BubbleChartDataSet(entries: entries)
        set.normalizeSizeEnabled = false
        set.setColor(combined ? .systemPurple : .systemBlue)
        return BubbleChartData(dataSet: set)
    }

    /// Configure axes only in the labelled scenario and retain automatic min/max handling on both dimensions.
    static func submit(_ kind: String, _ v: [Double], _ frame: CGRect, _ old: UIView?) -> ChartViewBase {
        let chart: ChartViewBase
        let data: DGCharts.ChartData
        switch kind {
        case "bar", "hbar", "stack", "signed", "barValues":
            let bar = old as? BarChartView ?? (kind == "hbar" ? HorizontalBarChartView(frame: frame) : BarChartView(frame: frame))
            if kind != "signed" { bar.leftAxis.axisMinimum = 0 }
            data = bars(v, kind)
            chart = bar
        case "mixed", "allmarks":
            let mixed = old as? CombinedChartView ?? CombinedChartView(frame: frame)
            mixed.leftAxis.axisMinimum = 0
            let combined = CombinedChartData()
            combined.barData = bars(v,kind)
            combined.lineData = lines(v,kind)
            if kind == "allmarks" {
                let points = v.enumerated().map { ChartDataEntry(x: Double($0.offset), y: $0.element * 0.5) }
                let scatter = ScatterChartDataSet(entries: points)
                scatter.setScatterShape(.circle)
                scatter.scatterShapeSize = 8
                scatter.setColor(.black)
                combined.scatterData = ScatterChartData(dataSet: scatter)
                combined.bubbleData = bubbles(v, in: mixed, combined: true)
                let prices = candles(v, showBody: true)
                if let set = prices.dataSets.first as? CandleChartDataSet {
                    set.barSpace = 0.19
                    set.shadowWidth = 1
                    set.increasingColor = .systemGreen
                    set.decreasingColor = .red
                }
                combined.candleData = prices
            }
            data = combined
            chart = mixed
        case "pie", "donut", "pieValues":
            let pie = old as? PieChartView ?? PieChartView(frame: frame)
            pie.drawEntryLabelsEnabled = false
            if kind == "pieValues" { pie.usePercentValuesEnabled = true }
            pie.drawHoleEnabled = kind == "donut"
            pie.holeRadiusPercent = 1.0 / 3
            pie.transparentCircleRadiusPercent = pie.holeRadiusPercent
            let set = PieChartDataSet(entries: v.map { PieChartDataEntry(value: $0) })
            set.colors = colors
            data = PieChartData(dataSet: set)
            chart = pie
        case "radar":
            let radar = old as? RadarChartView ?? RadarChartView(frame: frame)
            radar.yAxis.axisMinimum = 0
            radar.yAxis.axisMaximum = 100
            radar.yAxis.drawLabelsEnabled = false
            radar.yAxis.setLabelCount(6, force: true)
            radar.xAxis.labelFont = .systemFont(ofSize: 10)
            radar.minOffset = 16
            radar.webLineWidth = 1
            radar.innerWebLineWidth = 1
            radar.webAlpha = 1
            let set = RadarChartDataSet(entries: v.map { RadarChartDataEntry(value: $0) })
            set.drawFilledEnabled = true
            set.fillColor = .systemBlue
            set.fillAlpha = 0.4
            set.setColor(.systemBlue)
            data = RadarChartData(dataSet: set)
            chart = radar
        case "scatter", "symbols":
            let set = ScatterChartDataSet(entries: v.enumerated().map { ChartDataEntry(x: Double($0.offset), y: $0.element) })
            set.setColor(colors[0])
            set.setScatterShape(kind == "symbols" ? .triangle : .circle)
            set.scatterShapeSize = 6
            data = ScatterChartData(dataSet: set)
            chart = old as? ScatterChartView ?? ScatterChartView(frame: frame)
        case "bubble":
            let plot = old as? BubbleChartView ?? BubbleChartView(frame: frame)
            data = bubbles(v, in: plot, combined: false)
            chart = plot
        case "candle", "ohlc":
            data = candles(v, showBody: kind == "candle")
            chart = old as? CandleStickChartView ?? CandleStickChartView(frame: frame)
        default:
            let line = old as? LineChartView ?? LineChartView(frame: frame)
            line.leftAxis.axisMinimum = 0
            line.leftAxis.axisMaximum = 100
            data = lines(v,kind)
            chart = line
        }
        if let xy = chart as? BarLineChartViewBase {
            xy.leftAxis.enabled = kind == "axes"
            xy.rightAxis.enabled = false
            xy.xAxis.enabled = kind == "axes"
            xy.xAxis.labelPosition = .bottom
        }
        chart.legend.enabled = false
        chart.chartDescription.enabled = false
        data.setDrawValues(kind == "barValues" || kind == "pieValues")
        chart.data = data
        if kind == "barValues" { data.setValueFormatter(DefaultValueFormatter(decimals: 0)) }
        if kind == "pieValues" {
            let format = NumberFormatter()
            format.maximumFractionDigits = 0
            format.positiveSuffix = "%"
            data.setValueFormatter(DefaultValueFormatter(formatter: format))
        }
        return chart
    }
}
