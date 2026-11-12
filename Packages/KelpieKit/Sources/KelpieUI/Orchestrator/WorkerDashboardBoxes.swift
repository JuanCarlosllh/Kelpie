import KelpieCore
import SwiftUI

/// Only the user decides. The note reaches the orchestrator with the decision.
struct ApprovalBox: View {
    let terminal: TerminalID
    let approval: PendingApproval
    let model: WorkspaceModel
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "hand.raised.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("Approval").font(.callout.weight(.semibold))
                Text(approval.summary).font(.callout).lineLimit(4).textSelection(.enabled)
            }
            controls {
                TextField("Note for the orchestrator, optional", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(maxWidth: 360)
                    .onSubmit { decide(granted: true) }
                HStack(spacing: 6) {
                    Button("Grant") { decide(granted: true) }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .controlSize(.small)
                        .help("Let the worker move on, and tell the orchestrator")
                    Button("Refuse", role: .destructive) { decide(granted: false) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Stop the worker from moving on, and tell the orchestrator")
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Approval: \(approval.summary)")
    }

    private var controls: AnyLayout {
        AnyLayout.controls(for: model.workerPlacement)
    }

    private func decide(granted: Bool) {
        model.decideApproval(of: terminal, granted: granted, note: note)
    }
}

/// Only the user clones. A failure stays in the box, so the user can fix its cause and clone again.
struct CloneBox: View {
    let request: CloneRequest
    let model: WorkspaceModel
    @State private var isCloning = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "square.and.arrow.down.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("Clone").font(.callout.weight(.semibold))
                Text(request.url).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            }
            Text(request.reason).font(.callout).foregroundStyle(.secondary).lineLimit(3).textSelection(.enabled)
            controls {
                HStack(spacing: 6) {
                    Button("Clone", action: clone)
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .controlSize(.small)
                        .disabled(isCloning)
                        .help("Clone the repository into the projects folder of Settings > Orchestrator and add it as a project")
                    Button("Refuse", role: .destructive) { model.refuseClone(request.url) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(isCloning)
                        .help("Tell the orchestrator that you do not want this repository")
                }
                if isCloning {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Cloning…").foregroundStyle(.secondary)
                    }
                } else if let problem {
                    Text(problem).foregroundStyle(.red).lineLimit(3).textSelection(.enabled)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Clone request: \(request.url)")
    }

    private var controls: AnyLayout {
        AnyLayout.controls(for: model.workerPlacement)
    }

    private func clone() {
        problem = nil
        isCloning = true
        Task {
            defer { isCloning = false }
            do {
                try await model.cloneProject(request.url)
            } catch {
                problem = FailureText.of(error, from: .cloneProject)?.details ?? String(describing: error)
            }
        }
    }
}

private extension AnyLayout {
    /// A column is too narrow for a box's field and buttons on one line.
    static func controls(for placement: WorkerPlacement) -> AnyLayout {
        placement.isBeside ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
    }
}
