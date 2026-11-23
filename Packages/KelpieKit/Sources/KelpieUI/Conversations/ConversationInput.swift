import KelpieCore
import SwiftUI

/// The user types to the agent here rather than into its hidden terminal, and unsent text in that terminal goes with the next message.
struct ConversationInput: View {
    let model: WorkspaceModel
    let session: ConversationSession
    let place: ConversationPlace
    @State private var isFocused = false
    @State private var fieldHeight: CGFloat = 16
    @State private var focusRequest = 0

    private var state: AgentState? {
        session.agent
    }

    private var canInterrupt: Bool {
        state == .running || state == .waiting
    }

    private var canCompact: Bool {
        state == .idle || state == .done
    }

    private var isCompacting: Bool {
        session.outbox.messages.contains { $0.text == "/compact" || $0.text.hasPrefix("/compact ") }
    }

    private var isShell: Bool {
        Conversation.isShell(session.draft)
    }

    private var canSend: Bool {
        let hasText = !session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isShell { return state != nil && state != .waiting && session.images.isEmpty && session.draft.count > 1 }
        return state != nil && state != .waiting && (hasText || !session.images.isEmpty)
    }

    private var border: Color {
        isShell ? .orange : isFocused ? .accentColor : Color.primary.opacity(0.15)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SubagentTray(session: session)
            VStack(alignment: .leading, spacing: 6) {
                if !session.images.isEmpty { attachedImages }
                ConversationField(
                    text: session.draft, placeholder: placeholder, isEnabled: state != nil, accessibilityLabel: "Message \(place.speaker)", isShell: isShell,
                    focusRequest: focusRequest + session.focusRequest, height: $fieldHeight,
                    isFocused: $isFocused,
                    onChange: { session.draft = $0 },
                    onImages: { session.images += $0 },
                    onReturn: send,
                    onEscape: { if canInterrupt { model.interrupt(session) } },
                )
                .frame(height: fieldHeight)
                HStack(spacing: 8) {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(session.failure == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let usage = session.context {
                        ContextGauge(
                            usage: usage, canCompact: canCompact, isCompacting: isCompacting,
                            compact: { model.compact(session) },
                            compactWithInstructions: {
                                session.draft = "/compact "
                                focusRequest += 1
                            },
                        )
                    }
                    if place == .tab, let terminal = session.terminal {
                        Button("Show Terminal") { model.show(.terminal, of: terminal) }
                            .buttonStyle(.link)
                            .help("Show this tab's terminal, as View > Show Terminal does")
                    }
                    Button { model.interrupt(session) } label: { Label("Interrupt", systemImage: "stop.fill") }
                        .disabled(!canInterrupt)
                        .help(place == .orchestrator ? "Stop the orchestrator's turn, as Escape here and Command-period do" :
                            "Stop the turn, as Escape here does")
                    Button(isShell ? "Run" : "Send", action: send)
                        .buttonStyle(.borderedProminent)
                        .tint(isShell ? .orange : nil)
                        .disabled(!canSend)
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(isShell ? 0.08 : 0)))
        }
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(border, lineWidth: isShell ? 1.5 : 1))
        .animation(.easeOut(duration: 0.15), value: isShell)
        .readingColumn()
        .padding(.bottom, 14)
        .padding(.top, 6)
        .onChange(of: isFocused) { _, focused in
            if focused { model.noteConversationFocus(session, in: place) }
        }
    }

    private var attachedImages: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(session.images) { image in
                    AttachedImage(image: image) { session.images.removeAll { $0.id == image.id } }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.never)
    }

    private var placeholder: String {
        if state == nil { return place == .orchestrator ? "The orchestrator has not started" : "Claude Code is not running" }
        return "Message \(place.speaker), type / for a command or ! for the shell"
    }

    private var hint: String {
        if let failure = session.failure { return failure }
        if state == .waiting { return "\(place.speakerTitle) waits on a prompt. Answer it above, or in its terminal." }
        if isShell, !session.images.isEmpty { return "A shell command takes no images. Remove them to run it." }
        if isShell { return "Return runs this in \(place.shell), not as a message." }
        if state == .running { return "Return sends. A message queues while it works." }
        return "Return sends. Shift-Return adds a line."
    }

    private func send() {
        guard canSend else { return }
        session.failure = nil
        model.send(session.draft, images: session.images, in: session)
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
    func send(_ text: String, images: [DraftImage] = [], in session: ConversationSession) {
        guard let window else { return }
        Task {
            do {
                let message = try MessageImages.compose(text, images: window.saveImages(images, for: session))
                if let terminal = session.terminal {
                    _ = try await window.registry.run(
                        CommandDescriptor.sendToConversation.id,
                        arguments: ["terminal": String(terminal.rawValue), "text": message],
                    )
                } else {
                    _ = try await window.registry.run(CommandDescriptor.sendToOrchestrator.id, arguments: ["text": message])
                }
                session.draft = ""
                session.images = []
            } catch {
                session.failure = (error as? CommandError)?.reason ?? error.localizedDescription
            }
        }
    }

    func interrupt(_ session: ConversationSession) {
        if let terminal = session.terminal {
            run(.interruptConversation, ["terminal": String(terminal.rawValue)])
        } else {
            run(.interruptOrchestrator)
        }
    }

    func compact(_ session: ConversationSession) {
        if let terminal = session.terminal {
            run(.compactConversation, ["terminal": String(terminal.rawValue)])
        } else {
            run(.compactOrchestrator)
        }
    }

    /// A click into a tab's conversation focuses its pane, as a click into its terminal does.
    func noteConversationFocus(_ session: ConversationSession, in place: ConversationPlace) {
        guard place == .tab, let terminal = session.terminal, window?.workspace.focusedTerminal != terminal else { return }
        run(.selectTerminal, ["terminal": String(terminal.rawValue)])
    }
}
