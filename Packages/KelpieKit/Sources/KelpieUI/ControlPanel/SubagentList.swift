import KelpieCore
import SwiftUI

/// One line of icons and a count. A narrow column first drops the noun, then the icons.
struct SubagentList: View {
    private static let shown = 5

    let subagents: [Subagent]

    var body: some View {
        let ordered = subagents.filter(\.isRunning) + subagents.filter { !$0.isRunning }
        ViewThatFits(in: .horizontal) {
            line(ordered, icons: Self.shown, noun: true)
            line(ordered, icons: Self.shown, noun: false)
            line(ordered, icons: 0, noun: true)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .help(ordered.map { [$0.type ?? "Subagent", $0.task].compactMap(\.self).joined(separator: ": ") }.joined(separator: "\n"))
        .accessibilityElement()
        .accessibilityLabel(Subagent.summary(of: subagents))
    }

    private func line(_ ordered: [Subagent], icons: Int, noun: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.triangle.branch").font(.system(size: 9, weight: .semibold))
            ForEach(ordered.prefix(icons)) { AgentStateIcon(state: $0.isRunning ? .running : .done, size: 9) }
            if icons > 0, ordered.count > icons { Text("+\(ordered.count - icons)") }
            Text(Subagent.summary(of: subagents, noun: noun)).padding(.leading, 2)
        }
        .lineLimit(1)
        .fixedSize()
    }
}
