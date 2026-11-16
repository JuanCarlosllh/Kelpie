import Foundation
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

    /// Only a list of items closes with the prompt card, so the other states show it under their message.
    var showsItems: Bool {
        guard case let .items(items) = self else { return false }
        return !items.isEmpty
    }
}

/// The orchestrator's conversation, drawn from its transcript, as `docs/adr/0006` decides. Activity lives in the preview instead.
struct ConversationView: View {
    let model: WorkspaceModel

    var body: some View {
        VStack(spacing: 0) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if let prompt = model.orchestratorPrompt, !model.conversation.showsItems {
                OrchestratorPromptCard(prompt: prompt, model: model).padding(.horizontal, 20)
            }
            ConversationInput(model: model)
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Conversation")
    }

    @ViewBuilder private var content: some View {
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
        case let .items(items) where items.isEmpty:
            ContentUnavailableView(
                "Ask the Orchestrator",
                systemImage: "text.bubble",
                description: Text("Hand it an issue, or ask how your workers are doing."),
            )
        case let .items(items):
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            ConversationRow(item: item, model: model).id(index)
                        }
                        if let prompt = model.orchestratorPrompt { OrchestratorPromptCard(prompt: prompt, model: model) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    Color.clear.frame(height: 1).id("end")
                }
                .onAppear { proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: items.count) { proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: model.orchestratorPrompt) { proxy.scrollTo("end", anchor: .bottom) }
            }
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
            HStack {
                Spacer(minLength: 60)
                Text(text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .foregroundStyle(.white)
                    .background(Color.orchestrator, in: UnevenRoundedRectangle(
                        topLeadingRadius: 12, bottomLeadingRadius: 12, bottomTrailingRadius: 4, topTrailingRadius: 12, style: .continuous,
                    ))
                    .accessibilityLabel("You: \(text)")
            }
        case let .reply(text, _):
            VStack(alignment: .leading, spacing: 8) {
                Text(Self.markdown(text))
                    .textSelection(.enabled)
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                let workers = model.workers(mentionedIn: text)
                if !workers.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(workers, id: \.terminal) { mention in WorkerMention(mention: mention, model: model) }
                    }
                }
            }
            .accessibilityElement(children: .contain)
        case let .tools(calls):
            VStack(alignment: .leading, spacing: 4) {
                Button { isExpanded.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        Text(Self.summary(of: calls))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .clickable()
                .accessibilityValue(isExpanded ? "expanded" : "collapsed")
                if isExpanded {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(calls.enumerated()), id: \.offset) { _, call in
                            Text(call.label).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    .padding(.leading, 14)
                }
            }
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

    static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}

/// A worker that a reply names by its issue key or branch, one click from its preview.
private struct WorkerMention: View {
    let mention: WorkerSnapshot
    let model: WorkspaceModel

    var body: some View {
        let needsYou = mention.approval != nil || mention.agent == .waiting
        let tint: Color = needsYou ? .orange : .orchestrator
        Button { model.previewWorker(mention.terminal) } label: {
            HStack(spacing: 5) {
                Image(systemName: "point.3.connected.trianglepath.dotted").font(.system(size: 9, weight: .semibold))
                Text(model.workerName(mention))
                if needsYou { Text("· needs you") }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: .rect(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .clickable()
        .help("Show this worker in the preview")
    }
}

extension WorkspaceModel {
    func showOrchestrator(_ view: OrchestratorView) {
        run(.showOrchestratorView, ["view": view.rawValue])
    }

    func workerName(_ worker: WorkerSnapshot) -> String {
        jiraIssue(of: .worktree(worker.worktree))?.issue.key.rawValue ?? worker.branch
    }

    /// Workers whose issue key, branch or terminal the text names as a whole word, so KEL-1 never matches KEL-12.
    func workers(mentionedIn text: String) -> [WorkerSnapshot] {
        workerRows.map(\.worker).filter { worker in
            let key = jiraIssue(of: .worktree(worker.worktree))?.issue.key.rawValue
            return [key, worker.branch, "terminal \(worker.terminal.rawValue)"].compactMap(\.self).contains { Self.names($0, in: text) }
        }
    }

    private static func names(_ token: String, in text: String) -> Bool {
        let pattern = "(?<![A-Za-z0-9_-])" + NSRegularExpression.escapedPattern(for: token) + "(?![A-Za-z0-9_-])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
