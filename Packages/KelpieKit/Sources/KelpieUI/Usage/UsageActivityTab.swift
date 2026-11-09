import Charts
import KelpieCore
import SwiftUI

struct UsageActivityTab: View {
    let activity: ClaudeActivity?
    let isReading: Bool

    var body: some View {
        if let activity, activity.total > 0 || activity.cells.contains(where: { $0.tokens > 0 }) {
            VStack(alignment: .leading, spacing: 18) {
                UsageChartSection(title: "Projects", caption: "\(UsageText.tokens(activity.total)) tokens this week") {
                    ProjectChart(shares: activity.folders, total: activity.total)
                }
                UsageChartSection(title: "Models", caption: "This week") {
                    ModelChart(shares: activity.models, total: activity.total)
                }
                UsageChartSection(title: "When", caption: "Last 4 weeks, by hour") {
                    HourChart(cells: activity.cells)
                }
            }
        } else if isReading || activity == nil {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 80)
        } else {
            Text("No Claude Code replies in the last 4 weeks.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 80)
        }
    }
}

private func share(_ tokens: Int, of total: Int) -> String {
    guard total > 0 else { return "" }
    return (Double(tokens) / Double(total)).formatted(.percent.precision(.fractionLength(0)))
}

private struct ProjectChart: View {
    let shares: [ClaudeActivity.Share]
    let total: Int

    var body: some View {
        Chart(shares) { item in
            BarMark(x: .value("Tokens", item.tokens), y: .value("Project", item.name), height: .ratio(0.6))
                .foregroundStyle(Color.accentColor.gradient)
                .cornerRadius(3)
                .annotation(position: .trailing, spacing: 4) {
                    Text(share(item.tokens, of: total))
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisValueLabel()
            }
        }
        .frame(height: CGFloat(max(shares.count, 1)) * 24)
    }
}

private struct ModelChart: View {
    let shares: [ClaudeActivity.Share]
    let total: Int

    private static let palette: [Color] = [.accentColor, .purple, .teal, .orange, .gray]

    private func color(_ index: Int) -> Color {
        Self.palette[index % Self.palette.count]
    }

    var body: some View {
        HStack(spacing: 16) {
            Chart(Array(shares.enumerated()), id: \.element.name) { index, item in
                SectorMark(angle: .value("Tokens", item.tokens), innerRadius: .ratio(0.62), angularInset: 1.5)
                    .cornerRadius(2)
                    .foregroundStyle(color(index))
            }
            .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(shares.enumerated()), id: \.element.name) { index, item in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(color(index))
                            .frame(width: 7, height: 7)
                        Text(item.name)
                            .font(.caption)
                        Spacer()
                        Text(share(item.tokens, of: total))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// Darker cells are the hours with more tokens. The square root keeps a quiet hour visible next to a busy one.
private struct HourChart: View {
    let cells: [ClaudeActivity.Cell]

    private static let hours = (0 ..< 24).map(String.init)

    private var days: [String] {
        let calendar = Calendar.current
        let symbols = calendar.shortWeekdaySymbols
        return (0 ..< 7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }

    private var busiest: Int {
        cells.map(\.tokens).max() ?? 0
    }

    private func fill(_ tokens: Int) -> Color {
        guard tokens > 0, busiest > 0 else { return Color.secondary.opacity(0.08) }
        return Color.accentColor.opacity(0.2 + 0.8 * (Double(tokens) / Double(busiest)).squareRoot())
    }

    var body: some View {
        Chart(cells, id: \.self) { cell in
            RectangleMark(x: .value("Hour", String(cell.hour)), y: .value("Day", days[cell.day]), width: .ratio(0.86), height: .ratio(0.86))
                .foregroundStyle(fill(cell.tokens))
                .cornerRadius(2)
        }
        .chartXScale(domain: Self.hours)
        .chartYScale(domain: days)
        .chartXAxis {
            AxisMarks(values: ["0", "6", "12", "18"]) { _ in
                AxisValueLabel()
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisValueLabel()
            }
        }
        .frame(height: 120)
        .accessibilityLabel("Claude use by weekday and hour")
    }
}
