import KelpieCore
import SwiftUI

/// The orchestrator's subagents that still work, pinned on top of the input. A finished one lingers a moment with a check mark.
struct SubagentTray: View {
    private static let foldsAt = 3
    private static let linger: Duration = .seconds(4)

    let model: WorkspaceModel
    @State private var finishing: [Subagent] = []
    @State private var isExpanded = false

    private var running: [Subagent] {
        model.orchestratorSubagents.filter(\.isRunning)
    }

    private var shown: [Subagent] {
        running + finishing.filter { gone in !running.contains { $0.id == gone.id } }
    }

    var body: some View {
        let shown = shown
        VStack(alignment: .leading, spacing: 6) {
            if !shown.isEmpty {
                if shown.count >= Self.foldsAt {
                    Button { isExpanded.toggle() } label: { fold(count: running.count) }.buttonStyle(.plain)
                }
                if shown.count < Self.foldsAt || isExpanded {
                    ForEach(shown) { SubagentTrayRow(subagent: $0, run: run(of: $0)) }
                }
                Divider().padding(.top, 2).padding(.bottom, 8)
            }
        }
        .onChange(of: running.map(\.id)) { before, after in
            let ended = model.orchestratorSubagents.filter { before.contains($0.id) && !after.contains($0.id) }
            guard !ended.isEmpty else { return }
            finishing += ended
            Task {
                try? await Task.sleep(for: Self.linger)
                finishing.removeAll { gone in ended.contains { $0.id == gone.id } }
            }
        }
        .animation(.easeOut(duration: 0.2), value: shown.map(\.id))
    }

    private func fold(count: Int) -> some View {
        HStack(spacing: 6) {
            AgentStateIcon(state: count > 0 ? .running : .done, size: 11)
            Text(count == 1 ? "1 subagent working" : "\(count) subagents working").font(.callout.weight(.medium))
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).rotationEffect(.degrees(isExpanded ? 90 : 0))
            Spacer()
        }
        .foregroundStyle(.secondary)
        .contentShape(.rect)
        .accessibilityLabel(isExpanded ? "Hide subagents" : "Show subagents")
    }

    private func run(of subagent: Subagent) -> SubagentRun? {
        guard case let .items(items) = model.conversation else { return nil }
        return items.subagentRuns.last { $0.id == subagent.id }
    }
}

private struct SubagentTrayRow: View {
    let subagent: Subagent
    let run: SubagentRun?

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            AgentStateIcon(state: subagent.isRunning ? .running : .done, size: 11).padding(.top, 3)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(run?.description ?? subagent.task ?? "Subagent").lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 8)
                    meta.font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                if subagent.isRunning, let step = run?.step {
                    Text(step).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    private var kind: String {
        run?.kind ?? subagent.type ?? "general-purpose"
    }

    @ViewBuilder private var meta: some View {
        if let started = run?.started {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text("\(kind) · \(AgentBoard.age(from: started, to: subagent.isRunning ? context.date : run?.ended ?? context.date))")
            }
        } else {
            Text(kind)
        }
    }
}

/// A subagent in the conversation, where the orchestrator launched it. It expands to the result it brought back.
struct SubagentRunRow: View {
    let run: SubagentRun
    /// Whether the hooks say it still runs, nil when they do not know it.
    let liveIsRunning: Bool?
    @State private var isExpanded = false

    /// The hooks know best whether it still runs. The transcript misses the end of a subagent whose session went away.
    private var state: SubagentRun.State {
        guard let liveIsRunning else { return run.state }
        if liveIsRunning { return .running }
        return run.state == .running ? .finished : run.state
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            Group {
                if let result = run.result {
                    Text(result).textSelection(.enabled)
                } else {
                    Text(state == .running ? run.step ?? "Still working." : "It ended without a result.").foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        } label: {
            HStack(spacing: 6) {
                icon
                Text(run.description).lineLimit(1)
                Text(summary).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.caption)
        }
        .accessibilityLabel("Subagent \(run.description), \(state.rawValue)")
    }

    @ViewBuilder private var icon: some View {
        switch state {
        case .running: AgentStateIcon(state: .running, size: 10)
        case .finished: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .stopped: Image(systemName: "stop.circle").foregroundStyle(.secondary)
        }
    }

    private var summary: String {
        guard let started = run.started, let ended = run.ended else { return "· \(run.kind)" }
        return "· \(run.kind) · \(AgentBoard.age(from: started, to: ended))"
    }
}
