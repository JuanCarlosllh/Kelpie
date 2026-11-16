import KelpieCore
import SwiftUI

struct AgentCardView: View {
    private static let fileTools: Set<String> = ["Read", "Edit", "MultiEdit", "Write"]

    let card: BoardCard
    let colour: Color
    let activity: ToolActivity
    let isSelected: Bool
    let model: WorkspaceModel
    @State private var isHovered = false

    var body: some View {
        Button { model.selectAgent(card.id) } label: {
            VStack(alignment: .leading, spacing: 7) {
                titleRow
                HStack(spacing: 6) {
                    Circle().fill(colour).frame(width: 7, height: 7)
                    Text([card.projectName, card.branch].compactMap(\.self).joined(separator: " · "))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let worker = model.worker(holding: card.id) {
                        Spacer(minLength: 0)
                        WorkerMark(step: worker.step)
                    }
                }
                stateLines
                if model.worker(holding: card.id)?.approval != nil { approvalLink }
                if !card.detail.subagents.isEmpty { SubagentList(subagents: card.detail.subagents) }
                footer
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(card.space == .orchestrator ? Color.orchestrator.opacity(0.16) : .clear))
            }
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(border, lineWidth: isSelected ? 2 : 1))
            .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
            .opacity(card.state == .idle && !isSelected ? 0.75 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .clickable()
        .help("Open the terminal of \(card.title)")
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Opens its terminal")
        .contextMenu {
            Button("Open Terminal") { model.selectAgent(card.id) }
            if card.isBetweenTurns {
                Divider()
                Button(CommandDescriptor.closeTerminal.title) { model.closeTab(card.id) }
            }
        }
        .accessibilityActions {
            if card.isBetweenTurns { Button(CommandDescriptor.closeTerminal.title) { model.closeTab(card.id) } }
        }
    }

    /// The worker's agent may sit idle while its approval waits, so the card says what it waits for and where to decide.
    private var approvalLink: some View {
        Button { model.run(.selectSpace, ["space": Space.orchestrator.argument]) } label: {
            HStack(spacing: 6) {
                Text("Approval waits for you").foregroundStyle(.orange)
                Spacer(minLength: 4)
                Text("Open Orchestrator").fontWeight(.semibold).foregroundStyle(.orange)
            }
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.orange.opacity(0.4)))
        }
        .buttonStyle(.plain)
        .clickable()
        .help("Grant or refuse it in the orchestrator's space")
        .accessibilityLabel("Approval waits for you, open the orchestrator")
    }

    private var titleRow: some View {
        HStack(spacing: 8) {
            AgentStateIcon(state: card.state, size: 14)
            Text(card.title)
                .font(.system(size: 13.5, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            TimelineView(.periodic(from: .now, by: card.state == .waiting ? 1 : 60)) { context in
                Text(AgentBoard.age(from: card.since, to: context.date))
                    .font(.caption)
                    .fontWeight(card.state == .waiting ? .semibold : .regular)
                    .foregroundStyle(card.state == .waiting ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder private var stateLines: some View {
        let detail = card.detail
        switch card.state {
        case .waiting:
            Text(detail.question ?? "Waiting for input")
                .font(.callout.weight(.medium))
                .lineLimit(3)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 7, style: .continuous))
            if let tool = detail.tool, tool != "AskUserQuestion" { toolLine(tool, detail.target) }
            if let choices = detail.choices {
                AnswerButtons(card: card, choices: choices, model: model)
                Button("Open Terminal") { model.selectAgent(card.id) }
                    .buttonStyle(.link)
                    .controlSize(.small)
            } else {
                Button("Open Terminal") { model.selectAgent(card.id) }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.small)
            }
        case .running:
            if let tool = detail.tool { toolLine(tool, detail.target) } else { promptText("Thinking…") }
            if let prompt = detail.prompt { promptText(prompt) }
        case .done:
            Text("Finished").font(.callout.weight(.medium)).foregroundStyle(.green)
            if let prompt = detail.prompt { promptText(prompt) }
        case .idle:
            if let prompt = detail.prompt { promptText(prompt) }
        }
    }

    private func toolLine(_ tool: String, _ target: String?) -> some View {
        HStack(spacing: 6) {
            Text(tool)
                .font(.caption2.monospaced().weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: 5, style: .continuous))
            if let target {
                Text(Self.fileTools.contains(tool) ? (target as NSString).lastPathComponent : target)
                    .font(.caption.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(target)
            }
        }
    }

    private func promptText(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private var footer: some View {
        HStack(alignment: .bottom, spacing: 6) {
            if let pullRequest = model.pullRequest(of: card.space) {
                Chip {
                    PullRequestBadge(pullRequest: pullRequest, space: card.space, model: model)
                    Text("#\(pullRequest.number)")
                }
            }
            if let jira = model.jiraIssue(of: card.space) {
                Chip {
                    JiraIssueBadge(jira: jira, space: card.space, model: model)
                    Text(jira.issue.key.rawValue)
                }
            }
            if let name = card.model { Chip { Text(name) } }
            if let tokens = card.tokens { Chip { Text(tokens.formatted(.number.notation(.compactName))) } }
            Spacer(minLength: 4)
            ToolSparkline(terminal: card.id, activity: activity, tint: card.state == .running ? .yellow : .secondary)
        }
    }

    private var border: Color {
        if isSelected { return .accentColor }
        if card.state == .waiting { return .orange.opacity(0.55) }
        return isHovered ? Color.primary.opacity(0.15) : .clear
    }

    private var spokenLabel: String {
        let subagents = card.detail.subagents.isEmpty ? nil : Subagent.summary(of: card.detail.subagents)
        let worker = model.worker(holding: card.id).map { worker in worker.step.map { "worker, step \($0)" } ?? "worker" }
        let parts = [card.title, card.state.spokenName, worker, card.projectName, card.branch, card.state == .waiting ? card.detail.question : nil, subagents]
        return parts.compactMap(\.self).joined(separator: ", ")
    }
}

/// A permission dialog fits on one row. Question options can be long, so they stack with their numbers.
private struct AnswerButtons: View {
    let card: BoardCard
    let choices: AgentChoices
    let model: WorkspaceModel

    var body: some View {
        let options = Array(choices.labels.enumerated())
        if choices.kind == .permission {
            HStack(spacing: 6) {
                ForEach(options, id: \.offset) { index, label in button(index, label) }
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(options, id: \.offset) { index, label in button(index, label, numbered: true) }
            }
        }
    }

    @ViewBuilder
    private func button(_ index: Int, _ label: String, numbered: Bool = false) -> some View {
        let isDeny = choices.kind == .permission && index == choices.labels.count - 1
        let base = Button(role: isDeny ? .destructive : nil) {
            model.answerAgent(card.id, option: index + 1)
        } label: {
            Text(numbered ? "\(index + 1)  \(label)" : label)
                .lineLimit(1)
                .frame(maxWidth: numbered ? .infinity : nil, alignment: .leading)
        }
        .controlSize(.small)
        .help("Answer \(label) in the terminal of \(card.title), as key \(index + 1) does")
        .accessibilityLabel("Answer \(label) for \(card.title)")
        if index == 0 {
            base.buttonStyle(.borderedProminent).tint(.orange)
        } else {
            base.buttonStyle(.bordered)
        }
    }
}

struct Chip<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 3) { content }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
    }
}

struct ToolSparkline: View {
    let terminal: TerminalID
    let activity: ToolActivity
    let tint: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let buckets = activity.buckets(of: terminal, now: context.date)
            Canvas { graphics, size in
                let top = Double(max(3, buckets.max() ?? 0))
                let step = size.width / Double(buckets.count)
                for (index, count) in buckets.enumerated() {
                    let height = max(1, Double(count) / top * size.height)
                    let bar = CGRect(x: Double(index) * step, y: size.height - height, width: step - 1, height: height)
                    graphics.fill(Path(roundedRect: bar, cornerRadius: 0.8), with: .color(tint.opacity(0.7)))
                }
            }
        }
        .frame(width: 64, height: 18)
        .accessibilityHidden(true)
        .help("Tool calls in the last four minutes")
    }
}
