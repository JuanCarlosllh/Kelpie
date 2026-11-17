import KelpieCore
import SwiftUI

/// The user types to the orchestrator here, never into its hidden terminal, so Kelpie's own typing collides with nothing.
struct ConversationInput: View {
    let model: WorkspaceModel
    @FocusState private var isFocused: Bool

    private var state: AgentState? {
        model.orchestratorAgent
    }

    private var canInterrupt: Bool {
        state == .running || state == .waiting
    }

    private var canSend: Bool {
        state != nil && state != .waiting && !model.conversationDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(placeholder, text: Bindable(model).conversationDraft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1 ... 8)
                .focused($isFocused)
                .disabled(state == nil)
                .onKeyPress(.return, phases: .down) { press in
                    guard !press.modifiers.contains(.shift) else {
                        model.conversationDraft += "\n"
                        return .handled
                    }
                    send()
                    return .handled
                }
                .onKeyPress(.escape) {
                    guard canInterrupt else { return .ignored }
                    model.run(.interruptOrchestrator)
                    return .handled
                }
                .accessibilityLabel("Message the orchestrator")
            HStack(spacing: 8) {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(model.conversationFailure == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button { model.run(.interruptOrchestrator) } label: { Label("Interrupt", systemImage: "stop.fill") }
                    .disabled(!canInterrupt)
                    .help("Stop the orchestrator's turn, as Escape here and Command-period do")
                Button("Send", action: send)
                    .buttonStyle(.borderedProminent)
                    .tint(.orchestrator)
                    .disabled(!canSend)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isFocused ? Color.orchestrator : Color.primary.opacity(0.15)))
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .padding(.top, 6)
        .onAppear { isFocused = true }
    }

    private var placeholder: String {
        state == nil ? "The orchestrator has not started" : "Message the orchestrator, or type / for a command"
    }

    private var hint: String {
        if let failure = model.conversationFailure { return failure }
        if state == .waiting { return "The orchestrator waits on a prompt. Answer it above, or in its terminal." }
        if state == .running { return "Return sends. A message queues while it works." }
        return "Return sends. Shift-Return adds a line."
    }

    private func send() {
        guard canSend else { return }
        let text = model.conversationDraft
        model.conversationFailure = nil
        model.sendToOrchestrator(text)
    }
}

extension WorkspaceModel {
    /// The draft clears only once the host took the text, so a refusal keeps what the user wrote under the field.
    func sendToOrchestrator(_ text: String) {
        guard let registry = window?.registry else { return }
        Task {
            do {
                _ = try await registry.run(CommandDescriptor.sendToOrchestrator.id, arguments: ["text": text])
                conversationDraft = ""
            } catch {
                conversationFailure = (error as? CommandError)?.reason ?? error.localizedDescription
            }
        }
    }
}
