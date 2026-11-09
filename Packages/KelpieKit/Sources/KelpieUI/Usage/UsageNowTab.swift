import KelpieCore
import SwiftUI

struct UsageNowTab: View {
    let usage: ClaudeUsage
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let session = usage.session {
                UsageMeterRow(title: "Current session", caption: "5 hours", window: session, now: now, period: .session)
            }
            if let week = usage.week {
                UsageMeterRow(title: "This week", caption: "All models", window: week, now: now, period: .week)
            }
            if !usage.models.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(usage.models, id: \.name) { model in
                        UsageMeterRow(title: model.name, caption: "This week", window: model.window, now: now)
                    }
                }
            }
            if let extra = usage.extra {
                Divider()
                ExtraUsageRow(extra: extra)
            }
        }
    }
}

/// A row with a period gets the full bar with its pace. One without is a compact row of a single model.
struct UsageMeterRow: View {
    let title: String
    let caption: String
    let window: UsageWindow
    let now: Date
    var period: UsagePeriod?

    private var pace: UsagePace? {
        period.flatMap { UsagePace(window, period: $0, now: now) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(period == nil ? .callout : .body.weight(.medium))
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(window.percent)% used")
                    .font(period == nil ? .caption : .callout)
                    .monospacedDigit()
                    .foregroundStyle(window.level == .normal ? Color.secondary : window.level.tint)
            }
            if period != nil {
                UsagePaceBar(fraction: window.fraction, elapsed: pace?.elapsed, tint: window.level.tint)
                if let resetsAt = window.resetsAt {
                    Text(UsageText.reset(resetsAt, now: now))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                ProgressView(value: min(max(window.fraction, 0), 1))
                    .progressViewStyle(.linear)
                    .tint(window.level.tint)
                    .controlSize(.mini)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A bar with a tick where an even pace would be by now. Fill past the tick means the limit comes before the reset.
struct UsagePaceBar: View {
    let fraction: Double
    let elapsed: Double?
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                    .frame(height: 6)
                Capsule()
                    .fill(tint.gradient)
                    .frame(width: max(6, width * min(max(fraction, 0), 1)), height: 6)
                    .opacity(fraction > 0 ? 1 : 0)
                if let elapsed {
                    RoundedRectangle(cornerRadius: 0.75)
                        .fill(.primary.opacity(0.55))
                        .frame(width: 1.5, height: 11)
                        .offset(x: min(max(width * elapsed - 0.75, 0), width - 1.5))
                        .help("Even pace")
                }
            }
            .frame(height: 11)
            .animation(.smooth, value: fraction)
        }
        .frame(height: 11)
    }
}

struct ExtraUsageRow: View {
    let extra: ExtraUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("Extra usage")
                    .font(.callout)
                Spacer()
                Text(UsageText.extra(extra))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if let fraction = extra.fraction {
                ProgressView(value: min(fraction, 1))
                    .progressViewStyle(.linear)
                    .tint(UsageLevel(fraction: fraction).tint)
                    .controlSize(.mini)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
