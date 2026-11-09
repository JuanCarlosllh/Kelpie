import Charts
import KelpieCore
import SwiftUI

struct UsageHistoryTab: View {
    let usage: ClaudeUsage?
    let history: UsageHistory
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let session = usage?.session, let pace = UsagePace(session, period: .session, now: now) {
                UsageChartSection(title: "Current session", caption: "5 hours") {
                    SessionChart(points: history.sessionSeries(for: session), pace: pace, tint: session.level.tint, now: now)
                }
            }
            if let week = usage?.week, let series = history.weekSeries(for: week, now: now) {
                UsageChartSection(title: "This week", caption: "Use per day") {
                    WeekChart(week: series, tint: week.level.tint)
                }
            }
        }
    }
}

struct UsageChartSection<Content: View>: View {
    let title: String
    let caption: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content
        }
    }
}

/// The reads of the window so far, the even pace from empty to full, and where the current pace ends at the reset.
private struct SessionChart: View {
    let points: [UsagePoint]
    let pace: UsagePace
    let tint: Color
    let now: Date

    private var projection: [UsagePoint] {
        guard let last = points.last, let forecast = pace.forecast, forecast != .reached, pace.elapsed > 0 else { return [] }
        let perSecond = pace.fraction / (pace.elapsed * pace.end.timeIntervalSince(pace.start))
        return [last, UsagePoint(date: pace.end, fraction: last.fraction + perSecond * pace.end.timeIntervalSince(last.date))]
    }

    private var top: Double {
        max(1, (points + projection).map(\.fraction).max() ?? 0)
    }

    var body: some View {
        Chart {
            ForEach(points, id: \.date) { point in
                AreaMark(x: .value("Time", point.date), y: .value("Used", point.fraction))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.3), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", point.date), y: .value("Used", point.fraction), series: .value("Line", "Used"))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .interpolationMethod(.monotone)
            }
            ForEach([UsagePoint(date: pace.start, fraction: 0), UsagePoint(date: pace.end, fraction: 1)], id: \.date) { point in
                LineMark(x: .value("Time", point.date), y: .value("Used", point.fraction), series: .value("Line", "Even pace"))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            ForEach(projection, id: \.date) { point in
                LineMark(x: .value("Time", point.date), y: .value("Used", point.fraction), series: .value("Line", "Projection"))
                    .foregroundStyle(tint.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            RuleMark(x: .value("Now", now))
                .foregroundStyle(.secondary.opacity(0.4))
                .lineStyle(StrokeStyle(lineWidth: 1))
        }
        .chartXScale(domain: pace.start ... pace.end)
        .chartYScale(domain: 0 ... top)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour())
            }
        }
        .chartYAxis { UsageAxis.percent() }
        .frame(height: 110)
        .accessibilityLabel("Session use over time")
    }
}

/// Bars above the dashed line are days that used more than a seventh of the week.
private struct WeekChart: View {
    let week: UsageWeek
    let tint: Color

    private static let evenDay = 1.0 / 7

    private func label(_ day: UsageDay) -> String {
        day.start.formatted(.dateTime.weekday(.abbreviated))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Chart {
                ForEach(week.days, id: \.start) { day in
                    if let used = day.used {
                        BarMark(x: .value("Day", label(day)), y: .value("Used", used), width: .ratio(0.55))
                            .foregroundStyle(tint.gradient)
                            .cornerRadius(3)
                    }
                }
                RuleMark(y: .value("Even pace", Self.evenDay))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            .chartXScale(domain: week.days.map(label))
            .chartYScale(domain: 0 ... max(Self.evenDay * 1.4, week.days.compactMap(\.used).max() ?? 0))
            .chartYAxis { UsageAxis.percent() }
            .frame(height: 100)
            .accessibilityLabel("Weekly use per day")
            if week.before >= 0.005 {
                Text("\(Int((week.before * 100).rounded()))% was used before Kelpie's first read this week.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

enum UsageAxis {
    static func percent() -> some AxisContent {
        AxisMarks(position: .leading) { value in
            AxisGridLine()
            AxisValueLabel {
                if let fraction = value.as(Double.self) {
                    Text(fraction, format: .percent.precision(.fractionLength(0)))
                }
            }
        }
    }
}
