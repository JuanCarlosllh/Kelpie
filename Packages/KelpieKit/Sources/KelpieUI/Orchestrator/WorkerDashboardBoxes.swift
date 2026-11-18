import KelpieCore
import SwiftUI

/// Only the user decides. The note reaches the orchestrator with the decision.
struct ApprovalBox: View {
    let terminal: TerminalID
    let approval: PendingApproval
    let model: WorkspaceModel
    /// In the preview the summary shows whole, and the note field takes the width.
    var isRoomy = false
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WaitingText.make(symbol: "hand.raised.fill", label: "Approval", text: approval.summary)
                .font(.callout)
                .lineLimit(isRoomy ? nil : 4)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            controls {
                TextField("Note for the orchestrator, optional", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(maxWidth: isRoomy ? .infinity : 360)
                HStack(spacing: 6) {
                    Button("Grant") { decide(granted: true) }
                        .buttonStyle(.borderedProminent)
                        .tint(.attentionButton)
                        .controlSize(.small)
                        .help("Let the worker move on, and tell the orchestrator")
                    Button("Refuse") { decide(granted: false) }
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

/// A worker that nothing moved on after its turn ended. Nudge asks the orchestrator about it through the conversation.
struct StallBox: View {
    let terminal: TerminalID
    let worker: String
    let ended: Date
    let model: WorkspaceModel

    var body: some View {
        let controls = AnyLayout.controls(for: model.workerPlacement)
        return controls {
            WaitingText.make(symbol: "exclamationmark.arrow.circlepath", label: "Stalled", text: "Nothing moved it on after its turn ended.", isSecondary: true)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Nudge Orchestrator") { model.nudgeOrchestrator(about: terminal, worker: worker, ended: ended) }
                .buttonStyle(.bordered)
                .tint(.attentionButton)
                .controlSize(.small)
                .disabled(!model.isOrchestratorRunning)
                .help(model.isOrchestratorRunning ? "Ask the orchestrator to move this worker on" : "The orchestrator has not started")
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Stalled: nothing moved it on after its turn ended")
    }
}

extension WorkspaceModel {
    func nudgeOrchestrator(about terminal: TerminalID, worker: String, ended: Date) {
        run(.sendToOrchestrator, ["text": WorkerStall.nudge(worker: worker, terminal: terminal, ended: ended, now: Date())])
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
                        .tint(.attentionButton)
                        .controlSize(.small)
                        .disabled(isCloning)
                        .help("Clone the repository into the projects folder of Settings > Orchestrator and add it as a project")
                    Button("Refuse") { model.refuseClone(request.url) }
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
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 8, style: .continuous))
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

/// What a worker in Needs You waits on, in one or two lines. The preview shows it whole with its answers.
struct WaitingLine: View {
    enum Wait {
        case question(AgentDetail)
        case approval(PendingApproval)
    }

    let wait: Wait
    let open: () -> Void

    init(_ wait: Wait, open: @escaping () -> Void) {
        self.wait = wait
        self.open = open
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            WaitingText.make(symbol: symbol, label: label, text: text)
                .font(.callout)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(button, action: open)
                .buttonStyle(.borderedProminent)
                .tint(.attentionButton)
                .controlSize(.small)
                .help("Show it whole in the preview, with its answers")
        }
        .padding(8)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch wait {
        case .question: "questionmark.bubble.fill"
        case .approval: "hand.raised.fill"
        }
    }

    private var label: String {
        switch wait {
        case let .question(detail): detail.choices?.kind == .permission ? "Permission" : "Asks"
        case .approval: "Approval"
        }
    }

    private var text: String {
        switch wait {
        case let .question(detail): detail.question ?? [detail.tool, detail.target].compactMap(\.self).joined(separator: " · ")
        case let .approval(approval): approval.summary
        }
    }

    private var button: String {
        switch wait {
        case .question: "Answer…"
        case .approval: "Review…"
        }
    }
}

/// The icon and the label sit inside the paragraph, so a wrapped line starts at the left edge rather than under the label.
enum WaitingText {
    static func make(symbol: String, label: String, text: String, isSecondary: Bool = false) -> Text {
        let body = isSecondary ? Text(text).foregroundStyle(.secondary) : Text(text)
        return Text("\(Text(Image(systemName: symbol)).foregroundStyle(.attention)) \(Text(label).fontWeight(.semibold)) \(body)")
    }
}
