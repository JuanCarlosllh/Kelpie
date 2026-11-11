import KelpieCore
import SwiftUI

/// The workers of the orchestrator, below its terminal. It grows with its rows up to a cap and then scrolls.
struct WorkerDashboardView: View {
    static let maxHeight = 300.0

    let model: WorkspaceModel
    @State private var contentHeight = 0.0

    var body: some View {
        let groups = WorkerDashboard.groups(of: model.workerRows)
        VStack(alignment: .leading, spacing: 0) {
            Divider()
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
                .frame(height: min(contentHeight, Self.maxHeight))
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workers")
    }

    private func header(_ groups: [WorkerRowGroup]) -> some View {
        HStack(spacing: 8) {
            Text("Workers").font(.headline)
            Text(groups.isEmpty ? "None yet. Start one here, or ask the orchestrator." : summary(groups))
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button { model.showWorkerForm() } label: {
                Label("New Worker", systemImage: "plus")
            }
            .buttonStyle(.borderless)
            .help("Start a worker on a prompt and hand it to the orchestrator")
            .popover(isPresented: Bindable(model).isWorkerFormShown, arrowEdge: .top) { WorkerStartPopover(model: model) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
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
                        Circle().fill(colour).frame(width: 7, height: 7)
                        Text("\(worker.project) · \(worker.branch)")
                            .font(.callout.monospaced().weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let progress { tag(progress) }
                        Spacer(minLength: 4)
                        pullRequest
                        age
                    }
                    Text(worker.lastMessageLine ?? "No finished turn yet")
                        .font(.callout)
                        .foregroundStyle(worker.lastMessageLine == nil ? .tertiary : .secondary)
                        .lineLimit(1)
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

/// Only the user decides. The note reaches the orchestrator with the decision.
private struct ApprovalBox: View {
    let terminal: TerminalID
    let approval: PendingApproval
    let model: WorkspaceModel
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "hand.raised.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("Approval").font(.callout.weight(.semibold))
                Text(approval.summary).font(.callout).lineLimit(4).textSelection(.enabled)
            }
            HStack(spacing: 6) {
                TextField("Note for the orchestrator, optional", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(maxWidth: 360)
                    .onSubmit { decide(granted: true) }
                Button("Grant") { decide(granted: true) }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.small)
                    .help("Let the worker move on, and tell the orchestrator")
                Button("Refuse", role: .destructive) { decide(granted: false) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Stop the worker from moving on, and tell the orchestrator")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Approval: \(approval.summary)")
    }

    private func decide(granted: Bool) {
        model.decideApproval(of: terminal, granted: granted, note: note)
    }
}

/// Only the user clones. A failure stays in the box, so the user can fix its cause and clone again.
private struct CloneBox: View {
    let request: CloneRequest
    let model: WorkspaceModel
    @State private var isCloning = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "square.and.arrow.down.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("Clone").font(.callout.weight(.semibold))
                Text(request.url).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            }
            Text(request.reason).font(.callout).foregroundStyle(.secondary).lineLimit(3).textSelection(.enabled)
            HStack(spacing: 6) {
                Button("Clone", action: clone)
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.small)
                    .disabled(isCloning)
                    .help("Clone the repository into the projects folder of Settings > Orchestrator and add it as a project")
                Button("Refuse", role: .destructive) { model.refuseClone(request.url) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isCloning)
                    .help("Tell the orchestrator that you do not want this repository")
                if isCloning {
                    ProgressView().controlSize(.small)
                    Text("Cloning…").foregroundStyle(.secondary)
                } else if let problem {
                    Text(problem).foregroundStyle(.red).lineLimit(3).textSelection(.enabled)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Clone request: \(request.url)")
    }

    private func clone() {
        problem = nil
        isCloning = true
        Task {
            defer { isCloning = false }
            do {
                try await model.cloneProject(request.url)
            } catch {
                problem = FailureText.of(error, from: .cloneProject)?.details ?? String(describing: error)
            }
        }
    }
}
