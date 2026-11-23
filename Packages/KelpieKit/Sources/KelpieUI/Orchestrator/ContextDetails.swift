import Charts
import KelpieCore
import SwiftUI

/// The popover of the context gauge. Compaction starts only from its buttons.
struct ContextDetails: View {
    let usage: ContextUsage
    let canCompact: Bool
    let isCompacting: Bool
    let compact: () -> Void
    let compactWithInstructions: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if let parts = usage.parts {
                ContextComposition(parts: parts, window: usage.window)
            }
            if usage.history.count > 1 {
                ContextHistoryChart(history: usage.history, window: usage.window, tint: usage.level.tint, endsCompacted: usage.isCompacted)
            }
            if let compaction = usage.lastCompaction {
                CompactionRow(compaction: compaction)
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 320)
    }

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                UsageRing(fraction: usage.fraction, tint: usage.level.tint, lineWidth: 6)
                if usage.isCompacted {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                } else {
                    Text(usage.fraction, format: .percent.precision(.fractionLength(0)))
                        .font(.system(.callout, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(usage.level == .normal ? Color.primary : usage.level.tint)
                }
            }
            .frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 4) {
                Text("Context").font(.headline)
                Text(amount)
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let model = usage.model {
                    Text(model)
                        .font(.caption.monospaced())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var amount: String {
        guard let tokens = usage.tokens else { return "Kelpie measures it again after the next reply." }
        return "\(tokenCount(tokens)) of \(tokenCount(usage.window)) tokens"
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
}

private struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

/// A storage-style bar of the window. A part too small to see still gets a sliver.
private struct ContextComposition: View {
    let parts: ContextParts
    let window: Int

    private struct Part: Identifiable {
        let id: String
        let tokens: Int
        let color: Color
        let help: String
    }

    private var used: [Part] {
        [
            Part(id: "From cache", tokens: parts.cached, color: .blue, help: "What the last request read from the prompt cache"),
            Part(id: "New input", tokens: parts.new, color: .teal, help: "What the last request sent that the cache did not hold"),
            Part(id: "Last reply", tokens: parts.output, color: .purple, help: "What the orchestrator wrote in its last reply"),
        ]
    }

    private var free: Part {
        Part(id: "Free", tokens: max(window - parts.total, 0), color: Color.secondary.opacity(0.35), help: "What the window has left")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "In the context")
            bar
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 5) {
                GridRow {
                    legend(used[0])
                    legend(used[1])
                }
                GridRow {
                    legend(used[2])
                    legend(free)
                }
            }
        }
    }

    private var bar: some View {
        GeometryReader { geometry in
            HStack(spacing: 1.5) {
                ForEach(used.filter { $0.tokens > 0 }) { part in
                    Rectangle()
                        .fill(part.color.gradient)
                        .frame(width: max(3, geometry.size.width * Double(part.tokens) / Double(window)))
                        .help("\(part.id): \(tokenCount(part.tokens)) tokens")
                }
                Rectangle().fill(free.color)
            }
            .clipShape(Capsule())
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private func legend(_ part: Part) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(part.color)
                .frame(width: 7, height: 7)
            Text(part.id).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(tokenCount(part.tokens)).monospacedDigit()
        }
        .font(.caption)
        .help(part.help)
        .accessibilityElement(children: .combine)
    }
}

/// The context after each recent reply. A dashed line marks a compaction, where the line breaks.
private struct ContextHistoryChart: View {
    let history: [ContextSample]
    let window: Int
    let tint: Color
    let endsCompacted: Bool

    private var compactions: [Double] {
        let between = history.indices.dropFirst().filter { history[$0].run != history[$0 - 1].run }.map { Double($0) - 0.5 }
        return endsCompacted ? between + [Double(history.count) - 0.5] : between
    }

    private var top: Int {
        min(window, max(history.map(\.tokens).max() ?? 0, 1) * 5 / 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Over the last \(history.count) replies")
            Chart {
                ForEach(Array(history.enumerated()), id: \.offset) { index, sample in
                    AreaMark(
                        x: .value("Reply", Double(index)), y: .value("Tokens", sample.tokens), series: .value("Run", sample.run), stacking: .unstacked,
                    )
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.3), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                    LineMark(x: .value("Reply", Double(index)), y: .value("Tokens", sample.tokens), series: .value("Run", sample.run))
                        .foregroundStyle(tint)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .interpolationMethod(.monotone)
                }
                ForEach(compactions, id: \.self) { position in
                    RuleMark(x: .value("Compaction", position))
                        .foregroundStyle(.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                }
            }
            .chartXAxis(.hidden)
            .chartXScale(domain: 0 ... Double(history.count) - (endsCompacted ? 0.5 : 1))
            .chartYScale(domain: 0 ... top)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let tokens = value.as(Int.self) { Text(tokenCount(tokens)) }
                    }
                }
            }
            .frame(height: 86)
            .accessibilityLabel("Context size over the last replies")
        }
    }
}

private struct CompactionRow: View {
    let compaction: Compaction

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.right.and.arrow.up.left")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(.quaternary, in: .rect(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(compaction.isAutomatic ? "Automatic compaction" : "Manual compaction")
                    .font(.callout)
                Text(detail)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let when = compaction.date.map { date in
            Calendar.current.isDateInToday(date)
                ? "Today at \(date.formatted(date: .omitted, time: .shortened))"
                : date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
        }
        let from = compaction.tokensBefore.map { "from \(tokenCount($0)) tokens" }
        return [when, from].compactMap(\.self).joined(separator: ", ")
    }
}
