import Charts
import SwiftUI

/// One of player insights' charts: a dot a player. Tapping near one names him; the figures are all
/// in the list below, which is what VoiceOver reads.
struct InsightsChartCard: View {
    @Environment(AppModel.self) private var appModel
    let chart: PlayerExplorer.Chart
    @State private var selected: PlayerExplorer.Chart.Point?

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                Text(chart.label)
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                    .accessibilityAddTraits(.isHeader)
                if chart.points.isEmpty {
                    Text("No one in this list has both figures yet.")
                        .foregroundStyle(ToolkitColor.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    plot
                    caption
                }
                EliteNote(text: chart.note)
            }
        }
        .onChange(of: chart.points) { selected = nil }
    }

    private var plot: some View {
        // The equality line stops at the smaller of the two axes, so it never stretches the chart.
        let reach = min(chart.points.map(\.x).max() ?? 0, chart.points.map(\.y).max() ?? 0)
        return Chart {
            if chart.diagonal {
                ForEach([0, reach], id: \.self) { v in
                    LineMark(x: .value(chart.xLabel, v), y: .value(chart.yLabel, v))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(ToolkitColor.secondaryText)
                }
            }
            ForEach(chart.points) { point in
                PointMark(x: .value(chart.xLabel, point.x), y: .value(chart.yLabel, point.y))
                    .symbolSize(point == selected ? 140 : 34)
                    .foregroundStyle(point == selected ? ToolkitColor.primaryText : ToolkitColor.link.opacity(0.65))
            }
        }
        .chartXScale(domain: xDomain)
        .chartXAxisLabel(chart.xLabel)
        .chartYAxisLabel(chart.yLabel)
        .frame(height: 280)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        guard let frame = proxy.plotFrame else { return }
                        let origin = geometry[frame].origin
                        selected = nearest(CGPoint(x: location.x - origin.x, y: location.y - origin.y), proxy)
                    }
            }
        }
        // Charts adds its own summary of the axes, which says nothing useful about 200 dots.
        .accessibilityRepresentation {
            Text("Chart of \(chart.label) for \(chart.points.count) players. The figures are in the list below.")
        }
    }

    /// Prices start near £4m, so that chart starts there; the others start at nought.
    private var xDomain: ClosedRange<Double> {
        let xs = chart.points.map(\.x)
        let low = chart.key == "price" ? ((xs.min() ?? 0) - 0.3).rounded(.down) : min(0, xs.min() ?? 0)
        return low...max(low + 1, ((xs.max() ?? 1) + 0.2).rounded(.up))
    }

    /// The point closest to a tap, if one is within a fingertip.
    private func nearest(_ tap: CGPoint, _ proxy: ChartProxy) -> PlayerExplorer.Chart.Point? {
        var best: (point: PlayerExplorer.Chart.Point, distance: CGFloat)?
        for point in chart.points {
            guard let x = proxy.position(forX: point.x), let y = proxy.position(forY: point.y) else { continue }
            let distance = hypot(x - tap.x, y - tap.y)
            if distance < (best?.distance ?? 32) { best = (point, distance) }
        }
        return best?.point
    }

    @ViewBuilder private var caption: some View {
        if let selected {
            Button { appModel.router.openPlayer(selected.playerId) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selected.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ToolkitColor.link)
                    Text("\(selected.detail)\n\(chart.xLabel) \(Self.number(selected.x)) · \(chart.yLabel) \(Self.number(selected.y))")
                        .font(.footnote)
                        .foregroundStyle(ToolkitColor.secondaryText)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the player")
        } else {
            Text("Tap a dot to see who it is.")
                .font(.footnote)
                .foregroundStyle(ToolkitColor.secondaryText)
                .frame(minHeight: 44)
                .accessibilityHidden(true)
        }
    }

    private static func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2))) }
}
