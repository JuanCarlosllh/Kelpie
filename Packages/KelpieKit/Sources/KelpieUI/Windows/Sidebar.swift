import KelpieCore
import SwiftUI

struct Sidebar: View {
    private static let childIndent = 8.0
    private static let projectGap = 12.0
    private static let coordinates = "sidebar"

    let model: WorkspaceModel
    @State private var frames: [String: CGRect] = [:]
    @State private var marker = DropMarker()
    @FocusState private var isFocused: Bool
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let highlighted = highlightedID
        let marked = model.sidebarSelection.marked(in: rows)
        let shown = marked.isEmpty ? highlighted : nil
        let spaced = SidebarRow.spaced(in: rows, byProject: model.groupBy == .project)
        let groups = ProjectDrag.groups(of: rows, frames: frames)
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    controlPanelItem(isSelected: shown == SidebarRow.controlPanelID)
                    SidebarItem(isSelected: shown == SidebarRow.orchestratorID, isEmphasized: isEmphasized) {
                        SpaceAgents(model: model, space: .orchestrator, indent: 0) {
                            Label("Orchestrator", systemImage: "point.3.connected.trianglepath.dotted")
                        }
                    }
                    .onTapGesture { leave(to: .orchestrator) }
                    .accessibilityAction { leave(to: .orchestrator) }
                    .accessibilityActions { AgentActions(model: model, space: .orchestrator) }
                    .id(SidebarRow.orchestratorID)
                    SidebarItem(isSelected: shown == SidebarRow.scratchpadID, isEmphasized: isEmphasized) {
                        SpaceAgents(model: model, space: .scratchpad, indent: 0) {
                            Label("Scratchpad", systemImage: "note.text")
                        }
                    }
                    .onTapGesture { leave(to: .scratchpad) }
                    .accessibilityAction { leave(to: .scratchpad) }
                    .accessibilityActions { AgentActions(model: model, space: .scratchpad) }
                    ProjectsHeader(model: model)
                }
                .padding(.horizontal, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if model.projectOrder == .activity, rows.isEmpty {
                            Text("No agents in projects")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.top, 6)
                        }
                        ForEach(rows) { row in
                            if case let .group(group, count) = row {
                                SidebarGroupHeader(group: group, count: count)
                                    .padding(.top, spaced.contains(row.id) ? Self.projectGap : 0)
                                    .id(row.id)
                                    .transition(.opacity)
                                    .zIndex(1)
                            } else {
                                SidebarItem(isSelected: shown == row.id || row.markablePath.map(marked.contains) == true, isEmphasized: isEmphasized) {
                                    SpaceAgents(model: model, space: row.space, state: model.rowState(of: row), indent: indent(of: row)) {
                                        content(of: row)
                                            .padding(.leading, indent(of: row))
                                    }
                                }
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.coordinates)) } action: { frames[row.id] = $0 }
                                .modifier(ProjectDragSource(project: movable(row)?.id))
                                .padding(.top, spaced.contains(row.id) ? Self.projectGap : 0)
                                .disabled(row.isDeleting)
                                .onTapGesture { tap(row) }
                                .accessibilityAction { tap(row) }
                                .accessibilityValue(row.accessibilityValue)
                                .accessibilityActions { if !row.isDeleting { actions(for: row) } }
                                .contextMenu { if !row.isDeleting { menu(for: row) } }
                                .id(row.id)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                                // Rows slide in from under their header, so the header keeps the hover.
                                .zIndex(row.isHeader ? 1 : 0)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .coordinateSpace(.named(Self.coordinates))
                    .overlay(alignment: .topLeading) {
                        if let slot = marker.slot, let line = ProjectDrag.markerY(slot: slot, in: groups) {
                            ProjectInsertionMarker()
                                .padding(.horizontal, 8)
                                .offset(y: line - 1)
                                .allowsHitTesting(false)
                        }
                    }
                    .onDrop(of: [ProjectDrag.type], delegate: ProjectDrop(model: model, groups: groups, marker: $marker))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: rows.map(\.id))
                }
            }
            .focusable(interactions: .edit)
            .focusEffectDisabled()
            .focused($isFocused)
            .onChange(of: isFocused) { _, focused in
                model.sidebarHasFocus = focused
                if !focused { model.pullRequestCard.dismissPinned() }
            }
            .onChange(of: model.selected) {
                model.sidebarSelection.clear()
                model.sidebarHasFocus = isFocused
                model.pullRequestCard.dismissPinned()
            }
            .onChange(of: model.sidebarFocusRequested, initial: true) { _, requested in
                guard requested else { return }
                model.sidebarFocusRequested = false
                isFocused = true
            }
            .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                let offset = press.key == .upArrow ? -1 : 1
                return press.modifiers.contains(.option) ? moveProject(offset) : move(offset)
            }
            .onKeyPress(.leftArrow) {
                if model.isControlPanelShown { return .handled }
                if let fold = SidebarRow.collapsing(model.selected, in: rows, model: model) { self.fold(fold) }
                return .handled
            }
            .onKeyPress(.rightArrow) {
                if model.isControlPanelShown { return .handled }
                if let fold = SidebarRow.expanding(model.selected, in: rows, model: model) { self.fold(fold) }
                return .handled
            }
            .onKeyPress(.space) { previewPullRequest() }
            .onKeyPress(keys: [.delete], action: deleteMarked)
            .onKeyPress(keys: [.return, .tab, .escape]) { press in
                if press.key == .escape, !model.sidebarSelection.isEmpty {
                    model.sidebarSelection.clear()
                } else if model.isControlPanelShown {
                    model.controlPanelFocusRequested = true
                } else {
                    leave(to: model.selected)
                }
                return .handled
            }
            .onChange(of: highlighted) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: model.projects.map(\.id)) {
                if let highlighted { proxy.scrollTo(highlighted) }
            }
            .onChange(of: [model.projectOrder.rawValue, model.groupBy.rawValue]) {
                marker.exit()
                if let highlighted { proxy.scrollTo(highlighted) }
            }
        }
    }

    private var rows: [SidebarRow] {
        SidebarRow.rows(for: model, collapsed: model.collapsed, openDetached: model.openDetached)
    }

    private var highlightedID: String? {
        model.isControlPanelShown ? SidebarRow.controlPanelID : SidebarRow.highlighted(model.selected, in: rows, model: model)
    }

    private func controlPanelItem(isSelected: Bool) -> some View {
        SidebarItem(isSelected: isSelected, isEmphasized: isEmphasized) {
            ControlPanelRow(waiting: model.waitingAgents)
        }
        .onTapGesture(perform: showControlPanel)
        .accessibilityAction { showControlPanel() }
    }

    private var isEmphasized: Bool {
        isFocused && appearsActive
    }

    @ViewBuilder
    private func content(of row: SidebarRow) -> some View {
        switch row {
        case let .project(project, isMissing):
            ProjectRow(project: project, isMissing: isMissing, isBold: model.groupBy == .project)
        case let .header(project, isExpanded, isBusy):
            ProjectHeader(project: project, isExpanded: isExpanded, isBusy: isBusy, model: model) { toggle(project.id) }
        case let .base(project, label, pullRequest, jiraIssue) where model.groupBy == .project:
            HStack(spacing: 6) {
                Label {
                    HStack(spacing: 6) {
                        if let jiraIssue { JiraIssueBadge(jira: jiraIssue, space: .project(project.id), model: model) }
                        Text(label)
                            .help(project.folder)
                    }
                } icon: {
                    Image(systemName: "house")
                        .help(project.folder)
                }
                Spacer(minLength: 0)
                if let pullRequest { PullRequestBadge(pullRequest: pullRequest, space: .project(project.id), model: model) }
            }
        case let .base(project, label, pullRequest, jiraIssue):
            BaseRowView(project: project, branch: label, pullRequest: pullRequest, jiraIssue: jiraIssue, isBusy: model.busy.contains(project.id), model: model)
        case let .worktree(worktree):
            WorktreeRowView(row: worktree, model: model, project: model.groupBy == .project ? nil : model.projectName(of: .worktree(worktree.path)))
        case let .detached(_, paths, isExpanded):
            DetachedRowView(count: paths.count, isExpanded: isExpanded)
        case .group:
            EmptyView()
        }
    }

    @ViewBuilder
    private func menu(for row: SidebarRow) -> some View {
        switch row {
        case let .project(project, _), let .header(project, _, _):
            if movable(row) != nil {
                MoveProjectButtons(project: project.id, model: model, showsEnds: true)
                Divider()
            }
            RemoveProjectButton(project: project, model: model)
        case let .base(project, _, _, _):
            OpenJiraIssueButton(row: row, model: model)
            OpenPullRequestButton(row: row, model: model)
            if model.groupBy != .project { ProjectButtons(project: project, model: model) }
        case let .worktree(worktree):
            OpenJiraIssueButton(row: row, model: model)
            OpenPullRequestButton(row: row, model: model)
            DeleteWorktreeButton(path: worktree.path, marked: model.sidebarSelection.marked(in: rows), model: model)
        case .detached, .group:
            EmptyView()
        }
    }

    /// The hover buttons are hidden from VoiceOver, so a header offers them as actions, and a branch offers its pull request.
    @ViewBuilder
    private func actions(for row: SidebarRow) -> some View {
        if case let .header(project, _, _) = row {
            ProjectButtons(project: project, model: model)
        }
        if case let .base(project, _, _, _) = row, model.groupBy != .project {
            ProjectButtons(project: project, model: model)
        }
        if let project = movable(row) {
            MoveProjectButtons(project: project.id, model: model, showsEnds: false)
        }
        AgentActions(model: model, space: row.space)
        OpenJiraIssueButton(row: row, model: model)
        OpenPullRequestButton(row: row, model: model)
        if row.pullRequest != nil, let space = row.space {
            Button(CommandDescriptor.previewPullRequest.title) { model.run(.previewPullRequest, ["space": space.argument]) }
        }
        if case let .worktree(worktree) = row {
            DeleteWorktreeButton(path: worktree.path, marked: model.sidebarSelection.marked(in: rows), model: model)
        }
    }

    /// A move outside the project tree with Manual sort would change only the hidden manual order.
    private func movable(_ row: SidebarRow) -> Project? {
        model.canReorder ? row.movable : nil
    }

    /// The tree indents by depth, and a grouped list indents every row under its header.
    private func indent(of row: SidebarRow) -> Double {
        switch model.groupBy {
        case .project: Double(row.treeDepth) * Self.childIndent
        case .none: 0
        case .status, .pullRequest: Self.childIndent
        }
    }
}

private extension Sidebar {
    /// Command-click and Shift-click mark worktrees and keep the keys in the sidebar for Command-Delete.
    func tap(_ row: SidebarRow) {
        guard !row.isDeleting else { return }
        let modifiers = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
        if let path = row.markablePath, !modifiers.isDisjoint(with: [.command, .shift]) {
            isFocused = true
            return model.mark(path, extending: modifiers.contains(.shift), in: rows)
        }
        model.sidebarSelection.clear()
        if let fold = row.fold { return self.fold(fold) }
        if let space = row.space { leave(to: space) }
    }

    func toggle(_ project: ProjectID) {
        fold(.project(project))
    }

    func fold(_ fold: SidebarFold) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { model.toggle(fold) }
    }

    func deleteMarked(_ press: KeyPress) -> KeyPress.Result {
        let paths = model.deletionTargets(in: rows)
        guard press.modifiers.contains(.command), !paths.isEmpty else { return .ignored }
        model.deleteWorktrees(paths)
        return .handled
    }

    /// A failed window command shows an alert, so a row without a pull request leaves Space alone.
    func previewPullRequest() -> KeyPress.Result {
        guard rows.first(where: { $0.id == highlightedID })?.pullRequest != nil else { return .ignored }
        model.run(.previewPullRequest, ["space": model.selected.argument])
        return .handled
    }

    func move(_ offset: Int) -> KeyPress.Result {
        let stop = model.isControlPanelShown ? SidebarStop.controlPanel : .space(model.selected)
        switch SidebarStop.moving(offset, from: stop, in: rows, model: model) {
        case .controlPanel: model.run(.showControlPanel)
        case let .space(space): model.run(.selectSpace, ["space": space.argument])
        case nil: break
        }
        return .handled
    }

    func showControlPanel() {
        model.sidebarHasFocus = false
        model.run(.showControlPanel)
    }

    func moveProject(_ offset: Int) -> KeyPress.Result {
        if let project = SidebarRow.owner(of: model.selected, in: model) { model.moveProject(project, by: offset) }
        return .handled
    }

    /// Writing `isFocused = false` here would resign the terminal too, so the terminal takes the keys and SwiftUI follows.
    func leave(to space: Space) {
        guard space != model.selected || model.isControlPanelShown else {
            if space == .orchestrator { model.run(.selectSpace, ["space": space.argument]) }
            return model.focusTerminal()
        }
        model.sidebarHasFocus = false
        model.run(.selectSpace, ["space": space.argument])
    }
}

private struct ProjectRow: View {
    let project: Project
    let isMissing: Bool
    let isBold: Bool

    var body: some View {
        Label(project.name, systemImage: isMissing ? "exclamationmark.triangle" : "folder")
            .bold(isBold)
            .foregroundStyle(isMissing ? .secondary : .primary)
            .help(isMissing ? "The folder of this project is missing." : project.folder)
    }
}

private struct ProjectHeader: View {
    let project: Project
    let isExpanded: Bool
    let isBusy: Bool
    let model: WorkspaceModel
    let toggle: () -> Void
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Label(project.name, systemImage: "folder")
                .bold()
                .help(project.folder)
            if isHovered || isBusy {
                Spacer()
                HStack(spacing: 12) {
                    if isHovered {
                        Button(action: toggle) {
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isExpanded)
                        }
                        .buttonStyle(.borderless)
                        .hoverHighlight()
                        .help(isExpanded ? "Hide Worktrees" : "Show Worktrees")
                        .accessibilityHidden(true)
                    }
                    if isBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button(CommandDescriptor.createWorktree.title, systemImage: "plus.circle") {
                            model.createWorktree(in: project.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .hoverHighlight()
                        .help(CommandDescriptor.createWorktree.title)
                        .accessibilityHidden(true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: isHovered)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}
