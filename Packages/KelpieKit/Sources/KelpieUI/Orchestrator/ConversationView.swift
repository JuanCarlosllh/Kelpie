import AppKit
import KelpieCore
import SwiftUI

/// What the middle of the orchestrator's space shows: the conversation drawn over its terminal, or the terminal itself.
enum OrchestratorView: String, CaseIterable, Sendable {
    case conversation, terminal

    var title: String {
        switch self {
        case .conversation: "Conversation"
        case .terminal: "Terminal"
        }
    }
}

enum ConversationState: Equatable {
    case notStarted
    case loading
    case items([ConversationEntry])
    case unreadable
}

/// The orchestrator's conversation, drawn from its transcript, as `docs/adr/0006` decides. Activity lives in the preview instead.
struct ConversationView: View {
    /// Lines past this width get hard to follow, so a wide window centres the conversation instead of stretching it.
    static let readingWidth: CGFloat = 760

    let model: WorkspaceModel
    @State private var proxy = ConversationListProxy()

    var body: some View {
        VStack(spacing: 0) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if listedItems == nil, hasTail {
                VStack(alignment: .leading, spacing: 14) { ConversationTail(model: model) }.readingColumn().padding(.bottom, 8)
            }
            ConversationInput(model: model)
        }
        .background(Color.conversation)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Conversation")
    }

    private var isThinking: Bool {
        model.orchestratorAgent == .running
    }

    private var hasTail: Bool {
        !model.outbox.messages.isEmpty || isThinking || model.orchestratorPrompt != nil
    }

    /// Nil while the view shows a message instead of a list.
    private var listedItems: [ConversationEntry]? {
        guard case let .items(items) = model.conversation, !items.isEmpty || hasTail else { return nil }
        return items
    }

    @ViewBuilder private var content: some View {
        if let items = listedItems {
            list(items)
        } else {
            switch model.conversation {
            case .notStarted:
                ContentUnavailableView(
                    "The Orchestrator Has Not Started", systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("It starts when you open this space."),
                )
            case .loading:
                ProgressView().controlSize(.small)
            case .unreadable:
                ContentUnavailableView {
                    Label("No Conversation to Show", systemImage: "text.bubble")
                } description: {
                    Text("Kelpie cannot read the orchestrator's transcript yet. The terminal still shows everything.")
                } actions: {
                    Button("Show Terminal") { model.showOrchestrator(.terminal) }
                }
            case .items:
                ContentUnavailableView(
                    "Ask the Orchestrator",
                    systemImage: "text.bubble",
                    description: Text("Hand it an issue, or ask how your workers are doing."),
                )
            }
        }
    }

    /// The list follows its end only while the user reads there. A message the user sends brings it back.
    private func list(_ entries: [ConversationEntry]) -> some View {
        let live = Dictionary(model.orchestratorSubagents.map { ($0.id, $0.isRunning) }) { _, last in last }
        return ConversationList(entries: entries, context: model.replyContext, live: live, model: model, proxy: proxy)
            .overlay(alignment: .bottom) { NewMessagesButton(proxy: proxy) }
            .onChange(of: model.outbox.messages.last?.id) { _, sent in
                if sent != nil { proxy.scrollToEnd() }
            }
            .onChange(of: model.orchestratorPrompt) { _, prompt in
                if prompt != nil { proxy.noteNewBelow() }
            }
    }
}

/// Shows while something arrived below a conversation the user scrolled away from, and takes them there.
private struct NewMessagesButton: View {
    let proxy: ConversationListProxy

    var body: some View {
        ZStack {
            if proxy.hasNewBelow {
                Button("New Messages", systemImage: "arrow.down") { proxy.scrollToEnd() }
                    .buttonStyle(.glassProminent)
                    .help("Scroll to the end of the conversation")
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 12)
        .animation(.snappy, value: proxy.hasNewBelow)
    }
}

/// What closes the conversation: messages the transcript does not show yet, the thinking line and the orchestrator's prompt.
struct ConversationTail: View {
    let model: WorkspaceModel

    var body: some View {
        ForEach(model.outbox.messages) { message in
            if Conversation.isShell(message.text) {
                PendingShell(command: message.text, isQueued: message.isQueued)
            } else {
                UserBubble(text: message.text, pending: message.isQueued ? .queued : .sending)
            }
        }
        if model.orchestratorAgent == .running, let since = model.orchestratorSince { ThinkingRow(since: since) }
        if let prompt = model.orchestratorPrompt { AgentPromptCard(prompt: prompt, model: model) }
    }
}

/// The user's side of the conversation. A message Kelpie typed but the transcript does not show yet is dimmed and says why.
private struct UserBubble: View {
    enum Pending {
        case sending, queued
    }

    let text: String
    var pending: Pending?

    var body: some View {
        let message = MessageImages.split(text)
        VStack(alignment: .trailing, spacing: 3) {
            if !message.images.isEmpty {
                HStack(spacing: 6) {
                    Spacer(minLength: 60)
                    ForEach(message.images, id: \.self) { SentImage(path: $0) }
                }
                .opacity(pending == nil ? 1 : 0.7)
            }
            if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack {
                    Spacer(minLength: 60)
                    Text(message.text)
                        .textSelection(.enabled)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .foregroundStyle(.white)
                        .background(Color.accentColor, in: UnevenRoundedRectangle(
                            topLeadingRadius: 12, bottomLeadingRadius: 12, bottomTrailingRadius: 4, topTrailingRadius: 12, style: .continuous,
                        ))
                        .opacity(pending == nil ? 1 : 0.7)
                }
            }
            if let pending {
                Text(pending == .queued ? "Queued until the orchestrator ends its turn" : "Sending")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(message))
    }

    private func accessibilityText(_ message: (text: String, images: [String])) -> String {
        let images = message.images.isEmpty ? "" : message.images.count == 1 ? " with an image" : " with \(message.images.count) images"
        return (pending == .queued ? "You, queued\(images): " : "You\(images): ") + message.text
    }
}

/// A `!` command the transcript does not show yet. Claude Code drops the `!` when it records one, so the bubble does too.
private struct PendingShell: View {
    let command: String
    let isQueued: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack {
                Spacer(minLength: 60)
                ShellBubble(command: command.dropFirst().trimmingCharacters(in: .whitespaces)).opacity(0.7)
            }
            Text(isQueued ? "Queued until the orchestrator ends its turn" : "Sending to the orchestrator's shell")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// An image the user sent, read from the orchestrator's folder. A file that is gone shows a placeholder.
private struct SentImage: View {
    let path: String
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.primary.opacity(0.06))
            }
        }
        .frame(width: 120, height: 90)
        .clipShape(.rect(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .task(id: path) { image = await Self.load(path) }
        .help(path)
    }

    private static func load(_ path: String) async -> NSImage? {
        let data = await Task.detached { try? Data(contentsOf: URL(fileURLWithPath: path)) }.value
        return data.flatMap(NSImage.init(data:))
    }
}

/// A spinner and the time the turn has run, so the user sees that the orchestrator works between replies.
private struct ThinkingRow: View {
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Thinking…")
                Text(AgentBoard.age(from: since, to: context.date)).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The orchestrator is thinking")
        }
    }
}

/// The orchestrator keeps only a summary of what came before this line.
private struct CompactedRow: View {
    var body: some View {
        HStack(spacing: 8) {
            VStack { Divider() }
            Label("Conversation compacted", systemImage: "arrow.down.right.and.arrow.up.left")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize()
            VStack { Divider() }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A row of the conversation that SwiftUI draws: a message with images, a subagent, a shell command or a compaction.
/// `ReplyRowView` draws the others.
struct ConversationRow: View {
    let entry: ConversationEntry
    let liveIsRunning: Bool?
    let expansion: RowExpansion

    var body: some View {
        switch entry.item {
        case let .user(text, _):
            UserBubble(text: text).contextMenu { copy(text) }
        case .reply, .tools:
            EmptyView()
        case let .subagent(run):
            SubagentRunRow(run: run, liveIsRunning: liveIsRunning, isExpanded: expansion.binding(for: entry.id))
        case let .shell(command, output, _):
            ShellRow(command: command, output: output, isExpanded: expansion.binding(for: entry.id))
        case .compacted:
            CompactedRow()
        }
    }

    /// A message copies as the text the user wrote.
    private func copy(_ text: String) -> some View {
        Button("Copy Message") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }
}

extension Color {
    /// A shade lighter than the window in both appearances, so the conversation stands apart from the columns beside it.
    static let conversation = Color(nsColor: NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return NSColor.windowBackgroundColor.blended(withFraction: 0.04, of: .white) ?? .windowBackgroundColor
        }
        return .textBackgroundColor
    })
}

extension View {
    func readingColumn() -> some View {
        frame(maxWidth: ConversationView.readingWidth, alignment: .leading)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
    }
}

extension WorkspaceModel {
    func showOrchestrator(_ view: OrchestratorView) {
        run(.showOrchestratorView, ["view": view.rawValue])
    }
}
