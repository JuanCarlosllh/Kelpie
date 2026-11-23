import KelpieCore
import SwiftUI

/// A button, not a menu, because a macOS menu's label drops the ring. A click opens the details, which hold the compaction.
struct ContextGauge: View {
    let usage: ContextUsage
    let canCompact: Bool
    let isCompacting: Bool
    let compact: () -> Void
    let compactWithInstructions: () -> Void
    @State private var isShowingDetails = false

    var body: some View {
        Button { isShowingDetails.toggle() } label: {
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
        .popover(isPresented: $isShowingDetails, arrowEdge: .top) {
            ContextDetails(
                usage: usage, canCompact: canCompact, isCompacting: isCompacting,
                compact: {
                    isShowingDetails = false
                    compact()
                },
                compactWithInstructions: {
                    isShowingDetails = false
                    compactWithInstructions()
                },
            )
        }
        .help("\(summary) in the orchestrator's context. Click for details.")
        .accessibilityLabel("Orchestrator context")
        .accessibilityValue(summary)
        .accessibilityHint("Shows the context's details and the button that compacts it")
    }

    private var caption: String {
        if isCompacting { return "Compacting…" }
        if usage.isCompacted { return "Compacted" }
        return usage.fraction.formatted(.percent.precision(.fractionLength(0)))
    }

    private var summary: String {
        guard let tokens = usage.tokens else { return "Compacted, measured again after the next reply" }
        return "\(tokenCount(tokens)) of \(tokenCount(usage.window)) tokens"
    }
}

func tokenCount(_ tokens: Int) -> String {
    tokens.formatted(.number.notation(.compactName).precision(.significantDigits(1 ... 3)))
}
