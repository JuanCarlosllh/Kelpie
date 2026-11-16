import KelpieCore
import SwiftUI

/// The worker whose terminal the orchestrator's space shows at its right edge.
struct WorkerPreview: Equatable {
    let terminal: TerminalID
    let worker: WorkerSnapshot
}

/// The header above a previewed worker's terminal. The terminal itself is a surface that `TerminalStack` places below it.
struct WorkerPreviewView: View {
    let model: WorkspaceModel

    var body: some View {
        if let preview = model.preview {
            header(preview)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor))
                .overlay(alignment: .leading) { Color.orchestrator.opacity(0.6).frame(width: 1) }
        }
    }

    private func header(_ preview: WorkerPreview) -> some View {
        let worker = preview.worker
        let space = Space.worktree(worker.worktree)
        let title = WorkerTitle(
            branch: worker.branch, issue: model.jiraIssue(of: space).map { .init(key: $0.issue.key.rawValue, summary: $0.issue.summary) },
        )
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text("WORKER PREVIEW")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.orchestrator)
                    .fixedSize()
                Spacer(minLength: 4)
                Button { model.selectAgent(preview.terminal) } label: {
                    Image(systemName: "arrow.up.forward.square").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("Go to the worker's worktree. Command-click on a worker row does the same.")
                .accessibilityLabel("Open Worktree")
                Button { model.previewWorker(nil) } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("Close the preview")
                .accessibilityLabel("Close the preview")
            }
            HStack(spacing: 6) {
                Text(title.lead).font(.callout.monospaced().weight(.bold)).layoutPriority(1)
                if let summary = title.summary { Text(summary).font(.callout.weight(.semibold)) }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            Text([worker.project, title.branch ?? worker.branch, "terminal \(preview.terminal.rawValue)"].joined(separator: " · "))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .background(Color.orchestrator.opacity(0.12))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Worker preview, \(title.spoken)")
    }
}

extension WorkspaceModel {
    func previewWorker(_ terminal: TerminalID?) {
        run(.previewWorker, terminal.map { ["terminal": String($0.rawValue)] } ?? [:])
    }
}
