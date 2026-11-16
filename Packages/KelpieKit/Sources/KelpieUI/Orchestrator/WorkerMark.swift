import KelpieCore
import SwiftUI

/// Says that the orchestrator drives this agent, with the step of its workflow when it reported one.
struct WorkerMark: View {
    let step: String?

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 10, weight: .semibold))
            if let step { Text(step).font(.caption2.weight(.medium)).lineLimit(1) }
        }
        .foregroundStyle(Color.orchestrator)
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .background(Color.orchestrator.opacity(0.14), in: .rect(cornerRadius: 5, style: .continuous))
        .fixedSize()
        .help(step.map { "A worker of the orchestrator, in step \($0)" } ?? "A worker of the orchestrator")
        .accessibilityElement()
        .accessibilityLabel(step.map { "Worker, step \($0)" } ?? "Worker")
    }
}

extension WorkspaceModel {
    func worker(in space: Space) -> WorkerSnapshot? {
        guard case let .worktree(path) = space else { return nil }
        return workerRows.first { $0.worker.worktree == path }?.worker
    }

    func worker(holding terminal: TerminalID) -> WorkerSnapshot? {
        workerRows.first { $0.id == terminal }?.worker
    }
}
