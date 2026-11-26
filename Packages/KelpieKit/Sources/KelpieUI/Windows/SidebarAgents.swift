import KelpieCore
import SwiftUI

/// The name and icon of each agent kind. Only the UI shows them, so a new agent adds its entry here.
struct AgentLook: Equatable {
    static let genericSymbol = "sparkle"
    private static let known = ["claude": AgentLook(name: "Claude", symbol: "asterisk")]

    let name: String
    let symbol: String

    init(name: String, symbol: String) {
        self.name = name
        self.symbol = symbol
    }

    init(_ kind: AgentKind) {
        self = Self.known[kind.rawValue] ?? AgentLook(name: kind.rawValue, symbol: Self.genericSymbol)
    }
}

struct AgentLine: Identifiable, Equatable {
    let id: TerminalID
    let state: AgentState
    let look: AgentLook
    let label: String
    let since: Date
    let subagents: [Subagent]

    init(terminal: TerminalID, title: String, status: AgentStatus) {
        id = terminal
        state = status.shownState
        look = AgentLook(status.kind)
        label = "\(TabTitle.short(Self.withoutGlyph(title))) - \(look.name)"
        since = status.since
        subagents = status.detail.subagents
    }

    /// Agents put a status glyph such as ✳ before their title, and the line already shows the agent mark.
    static func withoutGlyph(_ title: String) -> String {
        title.replacing(glyph, with: "")
    }

    private nonisolated(unsafe) static let glyph = /^[^\p{L}\p{N}~\/.(\[]+\s+/

    static func lines(of terminals: [TerminalID], titles: [TerminalID: String], agents: [TerminalID: AgentStatus]) -> [AgentLine] {
        terminals.compactMap { id in agents[id].map { AgentLine(terminal: id, title: titles[id] ?? "Terminal", status: $0) } }
    }

    static func canCollapse(_ lines: [AgentLine]) -> Bool {
        lines.count > 1
    }

    static func age(from since: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(since)))
        return switch seconds {
        case ..<60: "now"
        case ..<3600: "\(seconds / 60)m"
        case ..<86400: "\(seconds / 3600)h"
        default: "\(seconds / 86400)d"
        }
    }
}

extension WorkspaceModel {
    func urgentState(of spaces: [Space]) -> AgentState? {
        spaces.flatMap { agents[$0] ?? [] }.map(\.state).max()
    }

    /// A collapsed project hides its base and worktree rows, so its header stands for all of them.
    func spaces(of project: ProjectID) -> [Space] {
        [.project(project)] + (repositories[project]?.worktrees.map { .worktree($0.path) } ?? [])
    }

    /// Other rows list their agents below them, so only a closed header or Detached row shows a state on the row.
    func rowState(of row: SidebarRow) -> AgentState? {
        switch row {
        case let .header(project, false, _): urgentState(of: spaces(of: project.id))
        case let .detached(_, paths, false): urgentState(of: paths.map(Space.worktree))
        default: nil
        }
    }

    func toggleAgents(_ space: Space) {
        if agentsCollapsed.remove(space) == nil { agentsCollapsed.insert(space) }
    }

    func answerAgent(_ id: TerminalID, option: Int) {
        run(.answerAgent, ["terminal": String(id.rawValue), "option": String(option)])
    }

    func selectAgent(_ id: TerminalID) {
        sidebarHasFocus = false
        run(.selectTerminal, ["terminal": String(id.rawValue)])
    }
}

/// A space row: its own label with an optional agent state at the end, then the agents of the space.
struct SpaceAgents<Label: View>: View {
    let model: WorkspaceModel
    let space: Space?
    var state: AgentState?
    let indent: Double
    @ViewBuilder let label: Label

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                label
                if let state {
                    Spacer(minLength: 4)
                    AgentStateIcon(state: state)
                }
            }
            .frame(minHeight: 32)
            if let space, let lines = model.agents[space] {
                AgentList(model: model, space: space, lines: lines)
                    .padding(.leading, indent)
                    .padding(.bottom, 6)
            }
            if let space, let lines = model.companions[space] {
                CompanionList(model: model, home: space, lines: lines)
                    .padding(.leading, indent)
                    .padding(.bottom, 6)
            }
        }
    }
}

/// The hidden buttons of the agent list, offered to VoiceOver as actions of the row.
struct AgentActions: View {
    let model: WorkspaceModel
    let space: Space?

    var body: some View {
        ForEach(space.flatMap { model.agents[$0] } ?? []) { line in
            let subagents = line.subagents.isEmpty ? "" : ", " + Subagent.summary(of: line.subagents)
            Button("Show \(line.label), \(line.state.spokenName)\(subagents)") { model.selectAgent(line.id) }
        }
    }
}

private struct AgentList: View {
    let model: WorkspaceModel
    let space: Space
    let lines: [AgentLine]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isCollapsed = AgentLine.canCollapse(lines) && model.agentsCollapsed.contains(space)
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 2) {
                if AgentLine.canCollapse(lines) {
                    header(isCollapsed: isCollapsed)
                }
                if isCollapsed {
                    HStack(spacing: 4) {
                        ForEach(lines) { line in AgentBadge(line: line) { model.selectAgent(line.id) } }
                    }
                } else {
                    ForEach(lines) { line in AgentLineView(line: line, now: context.date) { model.selectAgent(line.id) } }
                }
            }
        }
        .font(.callout)
        .accessibilityHidden(true)
    }

    private func header(isCollapsed: Bool) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { model.toggleAgents(space) }
        } label: {
            HStack {
                Text("\(lines.count) agents").foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
            }
            .frame(minHeight: 20)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight(spread: 2)
        .help(isCollapsed ? "Show Agents" : "Hide Agents")
    }
}

private struct AgentLineView: View {
    let line: AgentLine
    let now: Date
    let select: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                AgentStateIcon(state: line.state)
                AgentKindIcon(look: line.look)
                Text(line.label).truncationMode(.tail)
                Spacer(minLength: 4)
                Text(AgentLine.age(from: line.since, to: now))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(minHeight: 20)
            if !line.subagents.isEmpty {
                SubagentList(subagents: line.subagents).padding(.leading, 32).padding(.bottom, 3)
            }
        }
        .contentShape(.rect)
        .hoverHighlight(spread: 2)
        .onTapGesture(perform: select)
        .help(line.label)
    }
}

private struct AgentBadge: View {
    let line: AgentLine
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 3) {
            AgentStateIcon(state: line.state)
            AgentKindIcon(look: line.look)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.primary.opacity(isHovered ? 0.16 : 0.08), in: .rect(cornerRadius: 6, style: .continuous))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onTapGesture(perform: select)
        .help(line.label)
    }
}

private struct AgentKindIcon: View {
    let look: AgentLook

    var body: some View {
        Image(systemName: look.symbol)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.orange)
            .frame(width: 11, height: 11)
    }
}
