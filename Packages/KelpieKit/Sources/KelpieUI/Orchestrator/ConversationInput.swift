import KelpieCore
import SwiftUI

/// The user types to the orchestrator here, never into its hidden terminal, so Kelpie's own typing collides with nothing.
struct ConversationInput: View {
    let model: WorkspaceModel
    @State private var isFocused = false
    @State private var fieldHeight: CGFloat = 16

    private var state: AgentState? {
        model.orchestratorAgent
    }

    private var canInterrupt: Bool {
        state == .running || state == .waiting
    }

    private var canSend: Bool {
        let hasText = !model.conversationDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return state != nil && state != .waiting && (hasText || !model.conversationImages.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SubagentTray(model: model)
            VStack(alignment: .leading, spacing: 6) {
                if !model.conversationImages.isEmpty { attachedImages }
                ConversationField(
                    text: model.conversationDraft, placeholder: placeholder, isEnabled: state != nil, height: $fieldHeight, isFocused: $isFocused,
                    onChange: { model.conversationDraft = $0 },
                    onImages: { model.conversationImages += $0 },
                    onReturn: send,
                    onEscape: { if canInterrupt { model.run(.interruptOrchestrator) } },
                )
                .frame(height: fieldHeight)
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
                        .disabled(!canSend)
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isFocused ? Color.accentColor : Color.primary.opacity(0.15)))
        .readingColumn()
        .padding(.bottom, 14)
        .padding(.top, 6)
    }

    private var attachedImages: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(model.conversationImages) { image in
                    AttachedImage(image: image) { model.conversationImages.removeAll { $0.id == image.id } }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.never)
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
        model.conversationFailure = nil
        model.sendToOrchestrator(model.conversationDraft, images: model.conversationImages)
    }
}

/// A thumbnail of an image the draft carries, with a button that takes it off.
private struct AttachedImage: View {
    let image: DraftImage
    let remove: () -> Void

    var body: some View {
        Image(nsImage: image.preview)
            .resizable()
            .scaledToFill()
            .frame(width: 56, height: 56)
            .clipShape(.rect(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
            .overlay(alignment: .topTrailing) {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
                .padding(3)
                .help("Remove Image")
                .accessibilityLabel("Remove image")
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Attached image")
    }
}

extension WorkspaceModel {
    /// The draft clears only once the host took the text, so a refusal keeps what the user wrote and attached.
    func sendToOrchestrator(_ text: String, images: [DraftImage] = []) {
        guard let window else { return }
        Task {
            do {
                let message = try MessageImages.compose(text, images: window.saveOrchestratorImages(images))
                _ = try await window.registry.run(CommandDescriptor.sendToOrchestrator.id, arguments: ["text": message])
                conversationDraft = ""
                conversationImages = []
            } catch {
                conversationFailure = (error as? CommandError)?.reason ?? error.localizedDescription
            }
        }
    }
}
