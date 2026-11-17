import KelpieCore
import SwiftUI

/// The worker whose terminal or activity the orchestrator's space shows at its right edge.
struct WorkerPreview: Equatable {
    let terminal: TerminalID
    let worker: WorkerSnapshot
    let activity: [ActivityEntry]
    let waitingOn: AgentDetail?

    var prompt: AgentPrompt? {
        waitingOn.map { AgentPrompt(terminal: terminal, detail: $0, asker: .worker) }
    }
}

enum ShownPreview: Equatable {
    case worker(WorkerPreview, PreviewRequest.Tab)
    case orchestrator([ActivityEntry])

    var terminal: TerminalID? {
        guard case let .worker(preview, _) = self else { return nil }
        return preview.terminal
    }
}

/// The right edge of the orchestrator's space. On the Terminal tab it is only the header, and `TerminalStack` places the surface below it.
struct WorkerPreviewView: View {
    static let headerHeight = TerminalStack.Guest.headerHeight

    let model: WorkspaceModel

    var body: some View {
        if let preview = model.preview {
            VStack(spacing: 0) {
                switch preview {
                case let .worker(worker, tab):
                    workerHeader(worker, tab: tab)
                    if tab == .activity {
                        PreviewPromptSlot(prompt: worker.prompt, model: model)
                        ActivityTimeline(entries: worker.activity)
                    }
                case let .orchestrator(entries):
                    orchestratorHeader
                    ActivityTimeline(entries: entries)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor))
            .overlay(alignment: .leading) { Color.orchestrator.opacity(0.6).frame(width: 1) }
        }
    }

    private func workerHeader(_ preview: WorkerPreview, tab: PreviewRequest.Tab) -> some View {
        let worker = preview.worker
        let space = Space.worktree(worker.worktree)
        let title = WorkerTitle(
            branch: worker.branch, issue: model.jiraIssue(of: space).map { .init(key: $0.issue.key.rawValue, summary: $0.issue.summary) },
        )
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                label("WORKER PREVIEW")
                Spacer(minLength: 4)
                Button { model.selectAgent(preview.terminal) } label: {
                    Image(systemName: "arrow.up.forward.square").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("Go to the worker's worktree. Command-click on a worker row does the same.")
                .accessibilityLabel("Open Worktree")
                closeButton
            }
            HStack(spacing: 6) {
                Text(title.lead).font(.callout.monospaced().weight(.bold)).layoutPriority(1)
                if let summary = title.summary { Text(summary).font(.callout.weight(.semibold)) }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            Text([worker.project, title.branch ?? worker.branch, "terminal \(preview.terminal.rawValue)"].joined(separator: " · "))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            HStack(spacing: 2) {
                tabButton("Activity", tab: .activity, selected: tab, terminal: preview.terminal)
                tabButton("Terminal", tab: .terminal, selected: tab, terminal: preview.terminal)
            }
            .padding(.top, 4)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Preview")
        }
        .headerFrame()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Worker preview, \(title.spoken)")
    }

    private var orchestratorHeader: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                label("ORCHESTRATOR ACTIVITY")
                Spacer(minLength: 4)
                closeButton
            }
            Text("Orchestrator").font(.callout.weight(.bold))
            Text("What belongs to no worker: clones, launches and workers that left")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .headerFrame()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Orchestrator activity")
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.orchestrator)
            .fixedSize()
    }

    private var closeButton: some View {
        Button { model.previewWorker(nil) } label: {
            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
        }
        .buttonStyle(.borderless)
        .help("Close the preview")
        .accessibilityLabel("Close the preview")
    }

    private func tabButton(_ title: String, tab: PreviewRequest.Tab, selected: PreviewRequest.Tab, terminal: TerminalID) -> some View {
        let isSelected = tab == selected
        return Button { model.previewWorker(terminal, tab: tab) } label: {
            Text(title)
                .font(.callout.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .padding(.horizontal, 8)
                .padding(.bottom, 5)
                .overlay(alignment: .bottom) { if isSelected { Color.orchestrator.frame(height: 2) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .clickable()
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

private extension View {
    func headerFrame() -> some View {
        padding(.horizontal, 12)
            .padding(.top, 10)
            .frame(maxWidth: .infinity, minHeight: WorkerPreviewView.headerHeight, maxHeight: WorkerPreviewView.headerHeight, alignment: .topLeading)
            .background(Color.orchestrator.opacity(0.12))
    }
}

/// On the Terminal tab `TerminalStack` places this above the surface, and the Activity tab draws it above the timeline.
struct PreviewPromptSlot: View {
    let prompt: AgentPrompt?
    let model: WorkspaceModel

    var body: some View {
        if let prompt {
            AgentPromptCard(prompt: prompt, model: model)
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
                .overlay(alignment: .leading) { Color.orchestrator.opacity(0.6).frame(width: 1) }
        }
    }
}

/// Newest at the bottom, as a conversation reads, with each actor in a colour of its own.
struct ActivityTimeline: View {
    let entries: [ActivityEntry]

    var body: some View {
        if entries.isEmpty {
            Text("Nothing has happened yet.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                            row(entry, isLast: index == entries.count - 1).id(index)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .onAppear { proxy.scrollTo(entries.count - 1, anchor: .bottom) }
                .onChange(of: entries.count) { proxy.scrollTo(entries.count - 1, anchor: .bottom) }
            }
        }
    }

    private func row(_ entry: ActivityEntry, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                Circle().fill(entry.actor.tint).frame(width: 8, height: 8).padding(.top, 4)
                if !isLast { Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1).frame(maxHeight: .infinity) }
            }
            .frame(width: 10)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.actor.title).font(.caption.weight(.semibold)).foregroundStyle(entry.actor.tint)
                    Spacer(minLength: 4)
                    Text(entry.time, format: .dateTime.hour().minute()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Text(entry.line).font(.callout)
                if let detail = entry.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }
            }
            .padding(.bottom, 12)
        }
        .accessibilityElement(children: .combine)
    }
}

private extension ActivityEntry.Actor {
    var title: String {
        switch self {
        case .you: "You"
        case .orchestrator: "Orchestrator"
        case .worker: "Worker"
        case .kelpie: "Kelpie"
        }
    }

    var tint: Color {
        switch self {
        case .you: .orange
        case .orchestrator: .orchestrator
        case .worker: .blue
        case .kelpie: .secondary
        }
    }
}

extension WorkspaceModel {
    func previewWorker(_ terminal: TerminalID?, tab: PreviewRequest.Tab? = nil) {
        var arguments = terminal.map { ["terminal": String($0.rawValue)] } ?? [:]
        if terminal != nil, let tab { arguments["tab"] = tab.rawValue }
        run(.previewWorker, arguments)
    }

    func previewOrchestrator() {
        run(.previewWorker, ["orchestrator": "true"])
    }
}
