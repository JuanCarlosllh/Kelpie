import AppKit
import KelpieCore
import SwiftUI

extension TabMode {
    var title: String {
        switch self {
        case .conversation: "Conversation"
        case .terminal: "Terminal"
        }
    }
}

/// A conversation drawn from its transcript, as `docs/adr/0006` and `docs/adr/0008` decide. The orchestrator's activity lives in the preview.
struct ConversationView: View {
    /// Lines past this width get hard to follow, so a wide window centres the conversation instead of stretching it.
    static let readingWidth: CGFloat = 760

    let model: WorkspaceModel
    let session: ConversationSession
    let place: ConversationPlace
    @State private var proxy = ConversationListProxy()

    var body: some View {
        VStack(spacing: 0) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if listedItems == nil, hasTail {
                VStack(alignment: .leading, spacing: 14) { ConversationTail(model: model, session: session, place: place) }
                    .readingColumn().padding(.bottom, 8)
            }
            ConversationInput(model: model, session: session, place: place)
        }
        .background(Color.conversation)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(place == .orchestrator ? "Conversation" : "Claude Code conversation")
    }

    private var hasTail: Bool {
        !session.outbox.messages.isEmpty || session.agent == .running || session.waiting != nil
    }

    /// Nil while the view shows a message instead of a list.
    private var listedItems: [ConversationEntry]? {
        guard let items = session.items, !items.isEmpty || hasTail else { return nil }
        return items
    }

    @ViewBuilder private var content: some View {
        if let items = listedItems {
            list(items)
        } else {
            switch session.state {
            case .notStarted:
                if place == .orchestrator {
                    ContentUnavailableView(
                        "The Orchestrator Has Not Started", systemImage: "point.3.connected.trianglepath.dotted",
                        description: Text("It starts when you open this space."),
                    )
                } else {
                    ContentUnavailableView(
                        "Claude Code Is Not Running", systemImage: "text.bubble",
                        description: Text("The conversation shows while Claude Code runs in this terminal."),
                    )
                }
            case .loading:
                ProgressView().controlSize(.small)
            case .unreadable:
                ContentUnavailableView {
                    Label("No Conversation to Show", systemImage: "text.bubble")
                } description: {
                    Text("Kelpie cannot read the transcript of \(place.speaker) yet. The terminal still shows everything.")
                } actions: {
                    Button("Show Terminal") { model.showTerminal(of: session, in: place) }
                }
            case .items:
                if place == .orchestrator {
                    ContentUnavailableView(
                        "Ask the Orchestrator", systemImage: "text.bubble",
                        description: Text("Hand it an issue, or ask how your workers are doing."),
                    )
                } else {
                    ContentUnavailableView(
                        "Ask Claude Code", systemImage: "text.bubble",
                        description: Text("Type a message, / for a command or ! for the shell."),
                    )
                }
            }
        }
    }

    /// The list follows its end only while the user reads there. A message the user sends brings it back.
    private func list(_ entries: [ConversationEntry]) -> some View {
        let live = Dictionary(session.subagents.map { ($0.id, $0.isRunning) }) { _, last in last }
        var context = place == .orchestrator ? model.replyContext : model.replyContext.withoutWorkers
        context.speaker = place.speakerName
        return ConversationList(entries: entries, context: context, live: live, model: model, session: session, place: place, proxy: proxy)
            .overlay(alignment: .bottom) { NewMessagesButton(proxy: proxy) }
            .onChange(of: session.outbox.messages.last?.id) { _, sent in
                if sent != nil { proxy.scrollToEnd() }
            }
            .onChange(of: session.waiting) { _, waiting in
                if waiting != nil { proxy.noteNewBelow() }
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

/// What closes the conversation: messages the transcript does not show yet, the thinking line and the prompt the agent waits on.
struct ConversationTail: View {
    let model: WorkspaceModel
    let session: ConversationSession
    let place: ConversationPlace

    var body: some View {
        ForEach(session.outbox.messages) { message in
            if Conversation.isShell(message.text) {
                PendingShell(command: message.text, isQueued: message.isQueued, place: place)
            } else {
                UserBubble(text: message.text, pending: message.isQueued ? .queued : .sending, speaker: place.speaker)
            }
        }
        if session.agent == .running, let since = session.since {
            let tool = session.outbox.messages.isEmpty ? Conversation.runningTool(in: session.items ?? []) : nil
            ThinkingRow(since: since, speaker: place.speakerTitle, tool: tool)
        }
        if let waiting = session.waiting {
            AgentPromptCard(prompt: AgentPrompt(terminal: waiting.terminal, detail: waiting.detail, asker: place.asker), model: model)
        }
    }
}

/// The user's side of the conversation. A message Kelpie typed but the transcript does not show yet is dimmed and says why.
private struct UserBubble: View {
    enum Pending {
        case sending, queued
    }

    let text: String
    var pending: Pending?
    var speaker = "Claude Code"

    var body: some View {
        let message = MessageImages.split(text)
        VStack(alignment: .trailing, spacing: 3) {
            if !message.images.isEmpty {
                HStack(spacing: 6) {
                    Spacer(minLength: MessageCard.lead)
                    ForEach(message.images, id: \.self) { SentImage(path: $0) }
                }
                .opacity(pending == nil ? 1 : 0.7)
            }
            if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack {
                    Spacer(minLength: MessageCard.lead)
                    Text(Self.inline(message.text))
                        .textSelection(.enabled)
                        .padding(.horizontal, MessageCard.padding.width)
                        .padding(.vertical, MessageCard.padding.height)
                        .background(Color(nsColor: ReplyStyle.messageFill), in: .rect(cornerRadius: MessageCard.radius, style: .continuous))
                        .opacity(pending == nil ? 1 : 0.7)
                }
            }
            if let pending {
                Text(pending == .queued ? "Queued until \(speaker) ends its turn" : "Sending")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(message))
    }

    /// The card AppKit draws for a sent message renders inline markdown too, so a message reads the same before and after it lands.
    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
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
    let place: ConversationPlace

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack {
                Spacer(minLength: MessageCard.lead)
                ShellBubble(command: command.dropFirst().trimmingCharacters(in: .whitespaces)).opacity(0.7)
            }
            Text(isQueued ? "Queued until \(place.speaker) ends its turn" : "Sending to \(place.shell)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// An image the user sent, read from the folder it was saved in. A file that is gone shows a placeholder.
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

/// A spinner, what the turn runs now, and the time it has run, so the user sees what the agent does between replies.
private struct ThinkingRow: View {
    let since: Date
    let speaker: String
    /// Nil before the turn has run a tool.
    let tool: ToolCall?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                if let tool {
                    Image(systemName: tool.kind.symbol)
                    Text(tool.title)
                    if let subject = tool.subject { Text(subject).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle) }
                } else {
                    Text("Thinking…")
                }
                Text(AgentBoard.age(from: since, to: context.date)).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tool.map { "\(speaker) is running \($0.label)" } ?? "\(speaker) is thinking")
        }
    }
}

/// The agent's name and the time its turn began, as `ReplyLayout` draws it over the rows AppKit draws.
private struct TurnHeader: View {
    let speaker: String
    let date: Date?

    var body: some View {
        HStack(spacing: 0) {
            Text(speaker).fontWeight(.semibold).foregroundStyle(.secondary)
            if let date { Text(" · \(date.formatted(date: .omitted, time: .shortened))").foregroundStyle(.tertiary) }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The agent keeps only a summary of what came before this line.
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
    var speaker = "Claude Code"

    var body: some View {
        switch entry.item {
        case let .user(text, date):
            UserBubble(text: text).contextMenu { copy(text) }.modifier(HoverActions(text: text, date: date))
        case .reply, .tools:
            EmptyView()
        case let .subagent(run):
            VStack(alignment: .leading, spacing: ReplyLayout.headerGap) {
                if entry.opensTurn { TurnHeader(speaker: speaker, date: run.started) }
                SubagentRunRow(run: run, liveIsRunning: liveIsRunning, isExpanded: expansion.binding(for: entry.id))
            }
        case let .shell(command, output, _):
            ShellRow(command: command, output: output, isExpanded: expansion.binding(for: entry.id))
        case .compacted:
            CompactedRow()
        }
    }

    /// A message copies as the text the user wrote.
    private func copy(_ text: String) -> some View {
        Button("Copy Message") { HoverActions.copy(text) }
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
    func showOrchestrator(_ view: TabMode) {
        run(.showOrchestratorView, ["view": view.rawValue])
    }

    func show(_ mode: TabMode, of terminal: TerminalID) {
        run(.showTabMode, ["terminal": String(terminal.rawValue), "view": mode.rawValue])
    }

    /// The orchestrator flips its whole space. A tab flips itself, and the preview turns to the worker's terminal page.
    func showTerminal(of session: ConversationSession, in place: ConversationPlace) {
        switch place {
        case .orchestrator: showOrchestrator(.terminal)
        case .tab: if let terminal = session.terminal { show(.terminal, of: terminal) }
        case .preview: if let terminal = session.terminal { previewWorker(terminal, tab: .terminal) }
        }
    }
}
