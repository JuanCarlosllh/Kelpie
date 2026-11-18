import KelpieCore
import SwiftUI

/// The toolbar's compact view of both limits. A click opens the popover through the registry.
struct UsageBadge: View {
    let tasks: ClaudeUsageTasks
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                meter("5h", tasks.usage?.session)
                Rectangle()
                    .fill(.separator)
                    .frame(width: 1, height: 14)
                meter("7d", tasks.usage?.week)
            }
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(UsageText.summary(tasks.usage))
        .accessibilityLabel(UsageText.summary(tasks.usage))
        .opacity(tasks.refresh.error?.isLogin == true ? 0.5 : 1)
    }

    private func meter(_ label: String, _ window: UsageWindow?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            UsageRing(fraction: window?.fraction ?? 0, tint: window?.level.tint ?? .secondary, lineWidth: 1.5)
                .frame(width: 11, height: 11)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            Text(UsageText.percent(window))
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(window.map { $0.level == .normal ? Color.primary : $0.level.tint } ?? .secondary)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }
}

struct UsageRing: View {
    let fraction: Double
    let tint: Color
    var lineWidth: CGFloat = 2.5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(reduceMotion ? nil : .smooth, value: fraction)
    }
}
