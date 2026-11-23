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

private struct ContextDetails: View {
    let usage: ContextUsage
    let canCompact: Bool
    let isCompacting: Bool
    let compact: () -> Void
    let compactWithInstructions: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Context").font(.title3.weight(.semibold))
                    Spacer()
                    Text(headline)
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(usage.isCompacted || usage.level == .normal ? Color.secondary : usage.level.tint)
                }
                UsagePaceBar(fraction: usage.fraction, elapsed: nil, tint: usage.level.tint)
                if usage.isCompacted {
                    Text("Kelpie measures the context again after the orchestrator's next reply.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
                if let tokens = usage.tokens, let free = usage.free {
                    row("Used", "\(tokenCount(tokens)) tokens")
                    row("Free", "\(tokenCount(free)) tokens")
                }
                row("Window", "\(tokenCount(usage.window)) tokens")
                if let parts = usage.parts {
                    Divider().gridCellUnsizedAxes(.horizontal)
                    row("From cache", tokenCount(parts.cached), help: "What the last request read from the prompt cache")
                    row("New input", tokenCount(parts.new), help: "What the last request sent that the cache did not hold")
                    row("Last reply", tokenCount(parts.output), help: "What the orchestrator wrote in its last reply")
                }
                if usage.model != nil || usage.lastCompaction != nil {
                    Divider().gridCellUnsizedAxes(.horizontal)
                }
                if let model = usage.model {
                    row("Model", model)
                }
                if let compaction = usage.lastCompaction {
                    row("Last compaction", Self.describe(compaction))
                }
            }
            .font(.callout)
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 300)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !canCompact, !isCompacting {
                Text("Compacting waits until the orchestrator's turn ends.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Compact with Instructions…", action: compactWithInstructions)
                Spacer()
                Button(action: compact) {
                    if isCompacting {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text("Compacting…")
                        }
                    } else {
                        Text("Compact")
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            .disabled(!canCompact || isCompacting)
        }
    }

    private var headline: String {
        if usage.isCompacted { return "Compacted" }
        return "\(usage.fraction.formatted(.percent.precision(.fractionLength(0)))) used"
    }

    private func row(_ label: String, _ value: String, help: String? = nil) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .help(help ?? "")
            Text(value)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .help(help ?? "")
        }
    }

    private static func describe(_ compaction: Compaction) -> String {
        let kind = compaction.isAutomatic ? "Automatic" : "Manual"
        let when = compaction.date.map { date in
            Calendar.current.isDateInToday(date)
                ? date.formatted(date: .omitted, time: .shortened)
                : date.formatted(date: .abbreviated, time: .shortened)
        }
        let from = compaction.tokensBefore.map { "from \(tokenCount($0))" }
        return [kind, when.map { "at \($0)" }, from].compactMap(\.self).joined(separator: " ")
    }
}

private func tokenCount(_ tokens: Int) -> String {
    tokens.formatted(.number.notation(.compactName).precision(.significantDigits(3)))
}
