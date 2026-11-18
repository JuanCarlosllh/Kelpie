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
    case items([ConversationItem])
    case unreadable
}

/// The orchestrator's conversation, drawn from its transcript, as `docs/adr/0006` decides. Activity lives in the preview instead.
struct ConversationView: View {
    /// Lines past this width get hard to follow, so a wide window centres the conversation instead of stretching it.
    static let readingWidth: CGFloat = 760

    let model: WorkspaceModel

    var body: some View {
        VStack(spacing: 0) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if listedItems == nil, hasTail {
                VStack(alignment: .leading, spacing: 14) { tail }.readingColumn().padding(.bottom, 8)
            }
            ConversationInput(model: model)
        }
        .background(Color.conversation)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Conversation")
    }

    /// What closes the list: messages the transcript does not show yet, the thinking line and the orchestrator's prompt.
    @ViewBuilder private var tail: some View {
        ForEach(model.outbox.messages) { message in UserBubble(text: message.text, pending: message.isQueued ? .queued : .sending) }
        if isThinking, let since = model.orchestratorSince { ThinkingRow(since: since) }
        if let prompt = model.orchestratorPrompt { AgentPromptCard(prompt: prompt, model: model) }
    }

    private var isThinking: Bool {
        model.orchestratorAgent == .running
    }

    private var hasTail: Bool {
        !model.outbox.messages.isEmpty || isThinking || model.orchestratorPrompt != nil
    }

    /// Nil while the view shows a message instead of a list.
    private var listedItems: [ConversationItem]? {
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

    private func list(_ items: [ConversationItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        ConversationRow(item: item, model: model).id(index)
                    }
                    tail
                }
                .readingColumn()
                .padding(.vertical, 16)
                Color.clear.frame(height: 1).id("end")
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: items.count) { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: model.outbox) { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: isThinking) { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: model.orchestratorPrompt) { proxy.scrollTo("end", anchor: .bottom) }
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

private struct ConversationRow: View {
    let item: ConversationItem
    let model: WorkspaceModel
    @State private var isExpanded = false

    var body: some View {
        switch item {
        case let .user(text, _):
            UserBubble(text: text).contextMenu { copy(text) }
        case let .reply(text, _):
            ReplyView(text: text, model: model).contextMenu { copy(text) }
        case let .tools(calls):
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(calls.enumerated()), id: \.offset) { _, call in
                        Text(call.label).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Text(Self.summary(of: calls)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// A reply copies as the markdown the orchestrator wrote, so its lists and code survive a paste.
    private func copy(_ text: String) -> some View {
        Button("Copy Message") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    /// Such as "Used 3 tools · Atlassian, Bash".
    static func summary(of calls: [ToolCall]) -> String {
        var names: [String] = []
        for call in calls {
            let name = call.label.components(separatedBy: " · ").first ?? call.name
            if !names.contains(name) { names.append(name) }
        }
        let count = calls.count == 1 ? "Used 1 tool" : "Used \(calls.count) tools"
        return "\(count) · \(names.prefix(3).joined(separator: ", "))"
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
