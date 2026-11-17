import AppKit
import KelpieCore
import SwiftUI

/// The workers of the orchestrator. Below its terminals it grows with its rows up to a cap and then scrolls. Beside them it takes the full height.
struct WorkerDashboardView: View {
    static let maxHeight = 300.0

    let model: WorkspaceModel
    @State private var contentHeight = 0.0
    @State private var dragStart: Double?

    private var placement: WorkerPlacement {
        model.workerPlacement
    }

    var body: some View {
        if !placement.isBeside {
            VStack(spacing: 0) {
                Divider()
                content
            }
            .background(Color(nsColor: .windowBackgroundColor))
        } else {
            HStack(spacing: 0) {
                if placement == .right { Divider() }
                content.frame(maxHeight: .infinity, alignment: .top)
                if placement == .left { Divider() }
            }
            .frame(minWidth: WorkerColumn.widths.lowerBound, idealWidth: width, maxWidth: width)
            .layoutPriority(1)
            .background(Color(nsColor: .windowBackgroundColor))
            .overlay(alignment: placement == .left ? .trailing : .leading) { resizeHandle }
        }
    }

    private var content: some View {
        let groups = WorkerDashboard.groups(of: model.workerRows)
        return VStack(alignment: .leading, spacing: 0) {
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
                    .onGeometryChange(for: Double.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: placement.isBeside ? nil : min(contentHeight, Self.maxHeight))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workers")
    }

    private var width: Double {
        WorkerColumn.width(model.workerColumnWidth)
    }

    private var resizeHandle: some View {
        Color.clear
            .frame(width: 6)
            .contentShape(.rect)
            .pointerStyle(.columnResize)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let start = dragStart ?? width
                        dragStart = start
                        let change = placement == .left ? drag.translation.width : -drag.translation.width
                        model.resizeWorkerColumn(to: start + change)
                    }
                    .onEnded { _ in dragStart = nil },
            )
            .accessibilityHidden(true)
    }

    private func section(_ group: WorkerRowGroup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(group.group.title) \(group.rows.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(group.group == .needsYou ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .textCase(.uppercase)
                .padding(.leading, 2)
            ForEach(group.rows) { row in
                WorkerRowView(row: row, model: model)
            }
        }
    }
}

struct WorkerRowView: View {
    private static let indent = 23.0

    let row: WorkerRow
    let model: WorkspaceModel
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            opener
            WorkerChips(space: space, model: model).padding(.leading, Self.indent)
            if let waitingOn = row.waitingOn {
                AgentPromptCard(prompt: AgentPrompt(terminal: row.id, detail: waitingOn, asker: .worker), model: model, showsTitle: false)
                    .padding(.leading, Self.indent)
            }
            if let approval = row
                .approval { ApprovalBox(terminal: row.id, approval: approval, model: model).padding(.leading, Self.indent).id(approval.raised) }
            if row.stalled != nil, let ended = row.since {
                StallBox(terminal: row.id, worker: title.lead, ended: ended, model: model).padding(.leading, Self.indent)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: .rect(cornerRadius: 8, style: .continuous))
        .overlay {
            if model.preview?.terminal == row.id {
                RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.orchestrator, lineWidth: 1.5)
            }
        }
        .onHover { isHovered = $0 }
    }

    private var space: Space {
        .worktree(row.worker.worktree)
    }

    private var title: WorkerTitle {
        let issue = model.jiraIssue(of: space).map { WorkerTitle.Issue(key: $0.issue.key.rawValue, summary: $0.issue.summary) }
        return WorkerTitle(branch: row.worker.branch, issue: issue)
    }

    private var isBeside: Bool {
        model.workerPlacement.isBeside
    }

    private var opener: some View {
        let worker = row.worker
        let title = title
        return Button {
            if NSEvent.modifierFlags.contains(.command) { model.selectAgent(row.id) } else { model.previewWorker(row.id) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                stateIcon.padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(title.lead)
                            .font(.callout.monospaced().weight(.bold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let summary = title.summary, !isBeside { Text(summary).font(.callout.weight(.semibold)).lineLimit(1) }
                        Spacer(minLength: 4)
                        age
                    }
                    if let summary = title.summary, isBeside { Text(summary).font(.callout.weight(.semibold)).lineLimit(1) }
                    HStack(spacing: 6) {
                        Circle().fill(colour).frame(width: 7, height: 7)
                        Text(worker.project).lineLimit(1)
                        if let branch = title.branch { Text(branch).monospaced().lineLimit(1).truncationMode(.middle) }
                        if let progress, !isBeside { tag(progress) }
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    if let progress, isBeside { tag(progress) }
                    if row.waitingOn == nil {
                        Text(worker.lastMessageLine ?? "No finished turn yet")
                            .font(.callout)
                            .foregroundStyle(worker.lastMessageLine == nil ? .tertiary : .secondary)
                            .lineLimit(isBeside ? 2 : 1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .clickable()
        .help("Show the terminal of \(title.lead) beside the orchestrator. Command-click goes to its worktree.")
        .accessibilityLabel(spokenLabel(title))
        .accessibilityHint("Shows its terminal in the preview")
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
                    .foregroundStyle(waiting ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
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
            .foregroundStyle(Color.orchestrator)
            .background(Color.orchestrator.opacity(0.14), in: .rect(cornerRadius: 5, style: .continuous))
    }

    /// Such as "kit › review", or only the step when the worker started without a workflow.
    private var progress: String? {
        let parts = [row.worker.workflow, row.worker.step].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " › ")
    }

    private var colour: Color {
        model.projectColour(model.projects.first { $0.name == row.worker.project }?.id)
    }

    private var background: Color {
        if row.group == .needsYou { return .orange.opacity(isHovered ? 0.18 : 0.12) }
        return isHovered ? Color.primary.opacity(0.07) : Color(nsColor: .controlBackgroundColor)
    }

    private func spokenLabel(_ title: WorkerTitle) -> String {
        let worker = row.worker
        let parts = [title.spoken, worker.project, worker.agent?.spokenName ?? "no agent", progress, worker.lastMessageLine]
        return parts.compactMap(\.self).joined(separator: ", ")
    }
}

enum WorkerColumn {
    static let widths = 260.0 ... 520.0
    static let standardWidth = 320.0
    static let terminalMinWidth = 240.0

    static func width(_ saved: Double?) -> Double {
        min(max(saved ?? standardWidth, widths.lowerBound), widths.upperBound)
    }
}
