import KelpieCore
import SwiftUI

/// The worker whose terminal or activity the worker column shows.
struct WorkerPreview: Equatable {
    let terminal: TerminalID
    let worker: WorkerSnapshot
    let activity: [ActivityEntry]
    let waitingOn: AgentDetail?
    var approval: PendingApproval?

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

/// The preview page of the worker column. On the Terminal tab it is only the header, and `TerminalStack` places the surface below it.
struct WorkerPreviewView: View {
    static let headerHeight = TerminalStack.Guest.headerHeight

    let model: WorkspaceModel
    let preview: ShownPreview?

    var body: some View {
        if let preview {
            VStack(spacing: 0) {
                switch preview {
                case let .worker(worker, tab):
                    workerHeader(worker, tab: tab)
                    if tab == .activity {
                        if let approval = worker.approval {
                            ApprovalBox(terminal: worker.terminal, approval: approval, model: model, isRoomy: true)
                                .padding(10)
                                .id(approval.raised)
                        }
                        PreviewPromptSlot(prompt: worker.prompt, model: model)
                        ActivityTimeline(entries: worker.activity).id(worker.terminal)
                    } else if tab == .conversation {
                        if let session = model.conversations[worker.terminal] {
                            ConversationView(model: model, session: session, place: .preview)
                        } else {
                            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                case let .orchestrator(entries):
                    orchestratorHeader
                    ActivityTimeline(entries: entries)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                backButton
                Spacer(minLength: 4)
                Button { model.selectAgent(preview.terminal) } label: {
                    Image(systemName: "arrow.up.forward.square").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("Go to the worker's worktree. Command-click on a worker row does the same.")
                .accessibilityLabel("Open Worktree")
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
            Picker("View", selection: Binding(get: { tab }, set: { model.previewWorker(preview.terminal, tab: $0) })) {
                Text("Activity").tag(PreviewRequest.Tab.activity)
                Text("Conversation").tag(PreviewRequest.Tab.conversation)
                Text("Terminal").tag(PreviewRequest.Tab.terminal)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .controlSize(.small)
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
                backButton
                Spacer(minLength: 4)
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

    private var backButton: some View {
        Button { model.previewWorker(nil) } label: {
            Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
        }
        .buttonStyle(.borderless)
        .help("Back to Workers")
        .accessibilityLabel("Back to Workers")
    }
}

private extension View {
    func headerFrame() -> some View {
        padding(.horizontal, 12)
            .padding(.top, 10)
            .frame(maxWidth: .infinity, minHeight: WorkerPreviewView.headerHeight, maxHeight: WorkerPreviewView.headerHeight, alignment: .topLeading)
            .overlay(alignment: .bottom) { Divider() }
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
        }
    }
}

/// Newest at the top, under a mark for each day, with each actor in a colour of its own.
struct ActivityTimeline: View {
    let entries: [ActivityEntry]

    var body: some View {
        if entries.isEmpty {
            Text("Nothing has happened yet.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let days = entries.newestFirstByDay(in: .current)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(days, id: \.start) { day in
                        VStack(alignment: .leading, spacing: 0) {
                            dayMark(day.start, isFirst: day.start == days.first?.start)
                            ForEach(Array(day.entries.enumerated()), id: \.offset) { index, entry in
                                row(entry, isLast: day.start == days.last?.start && index == day.entries.count - 1)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    private func dayMark(_ day: Date, isFirst: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(spacing: 0) {
                rail.opacity(isFirst ? 0 : 1)
                Circle().strokeBorder(Color.secondary, lineWidth: 1.5).frame(width: 10, height: 10)
                rail
            }
            .frame(width: 10)
            Text(Self.title(of: day))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
            Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private static func title(of day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        let date = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        return day.formatted(calendar.isDate(day, equalTo: .now, toGranularity: .year) ? date : date.year())
    }

    private var rail: some View {
        Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1).frame(maxHeight: .infinity)
    }

    private func row(_ entry: ActivityEntry, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                Circle().fill(entry.actor.tint).frame(width: 8, height: 8).padding(.top, 4)
                if !isLast { rail }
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
        case .you: .accentColor
        case .orchestrator: .primary
        case .worker: .secondary
        case .kelpie: Color(nsColor: .tertiaryLabelColor)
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
