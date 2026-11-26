import AppKit
import KelpieCore
import SwiftUI

/// The list page of the worker column: the orchestrator's own activity, clone requests and the workers in their groups.
struct WorkerDashboardView: View {
    let model: WorkspaceModel

    var body: some View {
        let groups = WorkerDashboard.groups(of: model.workerRows)
        VStack(alignment: .leading, spacing: 0) {
            OrchestratorActivityRow(model: model)
                .padding(.horizontal, 12)
                .padding(.top, 10)
            if groups.isEmpty, model.cloneRequests.isEmpty {
                Text("No workers yet. Start one with New Worker, or ask the orchestrator.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
            if !model.cloneRequests.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.cloneRequests, id: \.url) { CloneBox(request: $0, model: model) }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            if !groups.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(groups) { group in
                            section(group)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workers")
    }

    private func section(_ group: WorkerRowGroup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(group.group.title) \(group.rows.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(group.group == .needsYou ? AnyShapeStyle(.attention) : AnyShapeStyle(.secondary))
                .padding(.leading, 2)
            ForEach(group.rows) { row in
                WorkerRowView(row: row, model: model)
            }
        }
    }
}

struct WorkerRowView: View {
    let row: WorkerRow
    let model: WorkspaceModel
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            opener
            WorkerChips(space: space, pullRequests: row.pullRequests, spaces: row.pullRequestSpaces, model: model)
            if let waitingOn = row.waitingOn {
                WaitingLine(.question(waitingOn)) { model.previewWorker(row.id, tab: .activity) }
            }
            if let approval = row.approval {
                WaitingLine(.approval(approval)) { model.previewWorker(row.id, tab: .activity) }
            }
            if row.stalled != nil, let ended = row.since {
                StallBox(terminal: row.id, worker: title.lead, ended: ended, model: model)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.workerRow(isHovered: isHovered), in: .rect(cornerRadius: 8, style: .continuous))
        .onHover { isHovered = $0 }
    }

    private var space: Space {
        .worktree(row.worker.worktree)
    }

    private var title: WorkerTitle {
        let issue = model.jiraIssue(of: space).map { WorkerTitle.Issue(key: $0.issue.key.rawValue, summary: $0.issue.summary) }
        return WorkerTitle(branch: row.worker.branch, issue: issue)
    }

    private var opener: some View {
        let worker = row.worker
        let title = title
        return Button {
            if NSEvent.modifierFlags.contains(.command) { model.selectAgent(row.id) } else { model.previewWorker(row.id) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    stateIcon.alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    Text(title.lead)
                        .font(.callout.monospaced().weight(.bold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    age
                }
                if let summary = title.summary { Text(summary).font(.callout.weight(.semibold)).lineLimit(1) }
                HStack(spacing: 6) {
                    Circle().fill(colour).frame(width: 7, height: 7)
                    Text(worker.project).lineLimit(1)
                    if let branch = title.branch { Text(branch).monospaced().lineLimit(1).truncationMode(.middle) }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                if let companions = worker.companions {
                    Text("Also in \(companions.map { [$0.project, $0.branch].compactMap(\.self).joined(separator: " ") }.formatted(.list(type: .and)))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if let progress { tag(progress) }
                if row.waitingOn == nil {
                    Text(worker.lastMessageLine ?? "No finished turn yet")
                        .font(.callout)
                        .foregroundStyle(worker.lastMessageLine == nil ? .tertiary : .secondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Show \(title.lead) in the worker column. Command-click goes to its worktree.")
        .accessibilityLabel(spokenLabel(title))
        .accessibilityHint("Shows it in the preview")
        .contextMenu { menu }
        .accessibilityActions { menu }
    }

    @ViewBuilder private var menu: some View {
        let items = model.menu(for: row.worker)
        ForEach(items.filter(\.isCopy)) { item in Button(item.title) { model.perform(item) } }
        if items.contains(where: \.isCopy), items.contains(where: { !$0.isCopy }) { Divider() }
        ForEach(items.filter { !$0.isCopy }) { item in Button(item.title) { model.perform(item) } }
        if row.stalled != nil, let ended = row.since, model.isOrchestratorRunning {
            Divider()
            Button("Nudge Orchestrator") { model.nudgeOrchestrator(about: row.id, worker: title.lead, ended: ended) }
        }
    }

    @ViewBuilder private var stateIcon: some View {
        if let state = row.worker.agent {
            AgentStateIcon(state: state, size: 13)
        } else {
            Image(systemName: "circle.dashed").font(.system(size: 13)).foregroundStyle(.tertiary).accessibilityLabel("no agent")
        }
    }

    @ViewBuilder private var age: some View {
        if let since = row.since {
            let waiting = row.worker.agent == .waiting
            TimelineView(.periodic(from: .now, by: waiting ? 1 : 60)) { context in
                Text(AgentBoard.age(from: since, to: context.date))
                    .font(.caption)
                    .fontWeight(waiting ? .semibold : .regular)
                    .foregroundStyle(waiting ? AnyShapeStyle(.attention) : AnyShapeStyle(.secondary))
                    .monospacedDigit()
            }
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .foregroundStyle(.secondary)
            .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 5, style: .continuous))
    }

    /// Such as "kit › review", or only the step when the worker started without a workflow.
    private var progress: String? {
        let parts = [row.worker.workflow, row.worker.step].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " › ")
    }

    private var colour: Color {
        model.projectColour(model.projects.first { $0.name == row.worker.project }?.id)
    }

    private func spokenLabel(_ title: WorkerTitle) -> String {
        let worker = row.worker
        let parts = [title.spoken, worker.project, worker.agent?.spokenName ?? "no agent", progress, worker.lastMessageLine]
        return parts.compactMap(\.self).joined(separator: ", ")
    }
}

extension Color {
    static func workerRow(isHovered: Bool) -> Color {
        isHovered ? Color.primary.opacity(0.07) : Color(nsColor: .controlBackgroundColor)
    }
}
