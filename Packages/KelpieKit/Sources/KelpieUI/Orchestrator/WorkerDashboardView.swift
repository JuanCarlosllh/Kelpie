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
            header(groups)
            if !model.cloneRequests.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.cloneRequests, id: \.url) { CloneBox(request: $0, model: model) }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            if !groups.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(groups) { group in
                            section(group)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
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

    @ViewBuilder private func header(_ groups: [WorkerRowGroup]) -> some View {
        let summary = Text(groups.isEmpty ? "None yet. Start one here, or ask the orchestrator." : summary(groups))
            .font(.callout)
            .foregroundStyle(.secondary)
        if !placement.isBeside {
            HStack(spacing: 8) {
                Text("Workers").font(.headline)
                summary.lineLimit(1)
                Spacer(minLength: 0)
                placementMenu
                newWorkerButton
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Workers").font(.headline)
                    Spacer(minLength: 0)
                    placementMenu
                    newWorkerButton
                }
                summary.lineLimit(2)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    private var newWorkerButton: some View {
        Button { model.showWorkerForm() } label: {
            Label("New Worker", systemImage: "plus")
        }
        .buttonStyle(.borderless)
        .fixedSize()
        .help("Start a worker on a prompt and hand it to the orchestrator")
        .popover(isPresented: Bindable(model).isWorkerFormShown, arrowEdge: placement.isBeside ? .bottom : .top) { WorkerStartPopover(model: model) }
    }

    private var placementMenu: some View {
        Menu {
            Picker("Worker List", selection: Binding(get: { placement }, set: { model.placeWorkers($0) })) {
                ForEach(WorkerPlacement.allCases, id: \.self) { option in
                    Label(option.title, systemImage: option.symbol).tag(option)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: placement.symbol)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Move the worker list below or beside the terminals")
        .accessibilityLabel("Worker list position")
        .accessibilityValue(placement.title)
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

    private func summary(_ groups: [WorkerRowGroup]) -> String {
        groups.map { group in
            let count = group.rows.count
            return switch group.group {
            case .needsYou: "\(count) \(count == 1 ? "needs" : "need") you"
            case .running: "\(count) running"
            case .done: "\(count) done"
            }
        }.joined(separator: " · ")
    }
}

struct WorkerRowView: View {
    private static let dot = 7.0

    let row: WorkerRow
    let model: WorkspaceModel
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            opener
            if let approval = row.approval { ApprovalBox(terminal: row.id, approval: approval, model: model).padding(.leading, 23).id(approval.raised) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: .rect(cornerRadius: 8, style: .continuous))
        .onHover { isHovered = $0 }
    }

    private var opener: some View {
        let worker = row.worker
        return Button { model.selectAgent(row.id) } label: {
            HStack(alignment: .top, spacing: 10) {
                stateIcon.padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle().fill(colour).frame(width: Self.dot, height: Self.dot)
                        Text(worker.project)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        pullRequest
                        age
                    }
                    HStack(spacing: 6) {
                        Text(worker.branch)
                            .font(.callout.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let progress, !model.workerPlacement.isBeside { tag(progress) }
                    }
                    .padding(.leading, Self.dot + 6)
                    if let progress, model.workerPlacement.isBeside { tag(progress).padding(.leading, Self.dot + 6) }
                    Text(worker.lastMessageLine ?? "No finished turn yet")
                        .font(.callout)
                        .foregroundStyle(worker.lastMessageLine == nil ? .tertiary : .secondary)
                        .lineLimit(model.workerPlacement.isBeside ? 2 : 1)
                        .padding(.leading, Self.dot + 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .clickable()
        .help("Open the terminal of the worker on \(worker.branch)")
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Opens its space and terminal")
        .contextMenu { menu }
        .accessibilityActions { menu }
    }

    @ViewBuilder private var menu: some View {
        let items = model.menu(for: row.worker)
        ForEach(items.filter(\.isCopy)) { item in Button(item.title) { model.perform(item) } }
        if items.contains(where: \.isCopy), items.contains(where: { !$0.isCopy }) { Divider() }
        ForEach(items.filter { !$0.isCopy }) { item in Button(item.title) { model.perform(item) } }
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

    @ViewBuilder private var pullRequest: some View {
        let space = Space.worktree(row.worker.worktree)
        if let pullRequest = model.pullRequest(of: space) {
            Chip {
                PullRequestBadge(pullRequest: pullRequest, space: space, model: model)
                Text("#\(pullRequest.number)")
            }
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.accentColor.opacity(0.14), in: .rect(cornerRadius: 5, style: .continuous))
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

    private var spokenLabel: String {
        let worker = row.worker
        let parts = [worker.project, worker.branch, worker.agent?.spokenName ?? "no agent", progress, worker.lastMessageLine]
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

private extension WorkerPlacement {
    var symbol: String {
        switch self {
        case .bottom: "rectangle.bottomthird.inset.filled"
        case .left: "sidebar.left"
        case .right: "sidebar.right"
        }
    }
}
