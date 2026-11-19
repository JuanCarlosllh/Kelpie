import KelpieCore
import SwiftUI

/// A button, not a menu, because a macOS menu's label drops the ring. Its context menu holds the compaction with instructions.
struct ContextGauge: View {
    let usage: ContextUsage
    let canCompact: Bool
    let isCompacting: Bool
    let compact: () -> Void
    let compactWithInstructions: () -> Void

    var body: some View {
        Button(action: compact) {
            HStack(spacing: 5) {
                if isCompacting {
                    ProgressView().controlSize(.mini)
                } else {
                    UsageRing(fraction: usage.fraction, tint: usage.level.tint, lineWidth: 1.5)
                        .frame(width: 11, height: 11)
                }
                Text(caption)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(usage.isCompacted || usage.level == .normal ? Color.secondary : usage.level.tint)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!canCompact || isCompacting)
        .contextMenu {
            Button("Compact Now", action: compact)
            Button("Compact with Instructions…", action: compactWithInstructions)
        }
        .help(help)
        .accessibilityLabel("Orchestrator context")
        .accessibilityValue(summary)
        .accessibilityHint("Compacts the orchestrator's conversation")
    }

    private var caption: String {
        if isCompacting { return "Compacting…" }
        if usage.isCompacted { return "Compacted" }
        return usage.fraction.formatted(.percent.precision(.fractionLength(0)))
    }

    private var summary: String {
        guard let tokens = usage.tokens else { return "Compacted, measured again after the next reply" }
        return "\(Self.count(tokens)) of \(Self.count(usage.window)) tokens"
    }

    private var help: String {
        let action = canCompact ? "Click to compact, or Control-click to compact with instructions." : "Compacting waits until the turn ends."
        return "\(summary) in the orchestrator's context. \(action)"
    }

    private static func count(_ tokens: Int) -> String {
        tokens.formatted(.number.notation(.compactName).precision(.significantDigits(3)))
    }
}
