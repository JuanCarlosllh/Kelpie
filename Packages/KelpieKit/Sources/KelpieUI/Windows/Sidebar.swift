import KelpieCore
import SwiftUI

struct Sidebar: View {
    private static let childIndent = 8.0
    private static let projectGap = 12.0
    private static let coordinates = "sidebar"

    let model: WorkspaceModel
    @State private var frames: [String: CGRect] = [:]
    @State private var marker: Int?
    @State private var hasDropped = false
    @FocusState private var isFocused: Bool
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let highlighted = highlightedID
        let spaced = SidebarRow.spaced(in: rows, byProject: model.groupBy == .project)
        let groups = ProjectDrag.groups(of: rows, frames: frames)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SidebarItem(isSelected: highlighted == SidebarRow.scratchpadID, isEmphasized: isEmphasized) {
                        SpaceAgents(model: model, space: .scratchpad, indent: 0) {
                            Label("Scratchpad", systemImage: "note.text")
                        }
                    }
                    .onTapGesture { leave(to: .scratchpad) }
                    .accessibilityAction { leave(to: .scratchpad) }
                    .accessibilityActions { AgentActions(model: model, space: .scratchpad) }
                    .id(SidebarRow.scratchpadID)
                    ProjectsHeader(model: model)
                    if model.projectOrder == .activity, rows.isEmpty {
                        Text("No agents in projects")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 6)
                    }
                    ForEach(rows) { row in
                        SidebarItem(isSelected: highlighted == row.id, isEmphasized: isEmphasized) {
                            SpaceAgents(model: model, space: row.space, state: model.rowState(of: row), indent: row.isChild ? Self.childIndent : 0) {
                                content(of: row)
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
                .padding(.horizontal, 8)
                .coordinateSpace(.named(Self.coordinates))
                .overlay(alignment: .topLeading) {
                    if let marker, let line = ProjectDrag.markerY(slot: marker, in: groups) {
                        ProjectInsertionMarker()
                            .padding(.horizontal, 8)
                            .offset(y: line - 1)
                            .allowsHitTesting(false)
                    }
                }
                .onDrop(of: [ProjectDrag.type], delegate: ProjectDrop(model: model, groups: groups, marker: $marker, hasDropped: $hasDropped))
                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: rows.map(\.id))
            }
            .focusable(interactions: .edit)
            .focusEffectDisabled()
            .focused($isFocused)
            .onChange(of: isFocused) { _, focused in
                model.sidebarHasFocus = focused
                if !focused { model.pullRequestCard.dismissPinned() }
            }
            .onChange(of: model.selected) {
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
                if let project = SidebarRow.collapsing(model.selected, in: rows, model: model) { toggle(project) }
                return .handled
            }
            .onKeyPress(.rightArrow) {
                if let project = SidebarRow.expanding(model.selected, in: rows, model: model) { toggle(project) }
                return .handled
            }
            .onKeyPress(.space) { previewPullRequest() }
            .onKeyPress(keys: [.return, .tab, .escape]) { _ in
                leave(to: model.selected)
                return .handled
            }
            .onChange(of: highlighted) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: model.projects.map(\.id)) {
                if let highlighted { proxy.scrollTo(highlighted) }
            }
            .onChange(of: model.projectOrder) {
                marker = nil
                if let highlighted { proxy.scrollTo(highlighted) }
            }
        }
    }

    private var rows: [SidebarRow] {
        SidebarRow.rows(for: model, collapsed: model.collapsed)
    }

    private var highlightedID: String? {
        SidebarRow.highlighted(model.selected, in: rows, model: model)
    }

    private var isEmphasized: Bool {
        isFocused && appearsActive
    }

    @ViewBuilder
    private func content(of row: SidebarRow) -> some View {
        switch row {
        case let .project(project, isMissing):
            ProjectRow(project: project, isMissing: isMissing)
        case let .header(project, isExpanded, isBusy):
            ProjectHeader(project: project, isExpanded: isExpanded, isBusy: isBusy, model: model) { toggle(project.id) }
        case let .base(project, label, pullRequest):
            HStack(spacing: 6) {
                Label(label, systemImage: "house")
                    .help(project.folder)
                Spacer(minLength: 0)
                if let pullRequest { PullRequestBadge(pullRequest: pullRequest, space: .project(project.id), model: model) }
            }
            .padding(.leading, Self.childIndent)
        case let .worktree(worktree):
            WorktreeRowView(row: worktree, model: model)
                .padding(.leading, Self.childIndent)
        case let .group(group, count):
            HStack {
                Text(group.title)
                Spacer()
                Text(count, format: .number).monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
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
        case .base: OpenPullRequestButton(row: row, model: model)
        case let .worktree(worktree):
            OpenPullRequestButton(row: row, model: model)
            DeleteWorktreeButton(path: worktree.path, model: model)
        case .group:
            EmptyView()
        }
    }

    /// The hover buttons are hidden from VoiceOver, so a header offers them as actions, and a branch offers its pull request.
    @ViewBuilder
    private func actions(for row: SidebarRow) -> some View {
        if case let .header(project, _, _) = row {
            Button(CommandDescriptor.createWorktree.title) { model.createWorktree(in: project.id) }
            RemoveProjectButton(project: project, model: model)
        }
        if let project = movable(row) {
            MoveProjectButtons(project: project.id, model: model, showsEnds: false)
        }
        AgentActions(model: model, space: row.space)
        OpenPullRequestButton(row: row, model: model)
        if row.pullRequest != nil, let space = row.space {
            Button(CommandDescriptor.previewPullRequest.title) { model.run(.previewPullRequest, ["space": space.argument]) }
        }
        if case let .worktree(worktree) = row {
            DeleteWorktreeButton(path: worktree.path, model: model)
        }
    }

    /// A move outside Manual would change only the hidden manual order.
    private func movable(_ row: SidebarRow) -> Project? {
        model.projectOrder == .manual ? row.movable : nil
    }

    private func tap(_ row: SidebarRow) {
        guard !row.isDeleting else { return }
        if case let .header(project, _, _) = row { return toggle(project.id) }
        if let space = row.space { leave(to: space) }
    }

    private func toggle(_ project: ProjectID) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { model.toggle(project) }
    }

    /// A failed window command shows an alert, so a row without a pull request leaves Space alone.
    private func previewPullRequest() -> KeyPress.Result {
        guard rows.first(where: { $0.id == highlightedID })?.pullRequest != nil else { return .ignored }
        model.run(.previewPullRequest, ["space": model.selected.argument])
        return .handled
    }

    private func move(_ offset: Int) -> KeyPress.Result {
        if let space = SidebarRow.moving(offset, from: model.selected, in: rows, model: model) {
            model.run(.selectSpace, ["space": space.argument])
        }
        return .handled
    }

    private func moveProject(_ offset: Int) -> KeyPress.Result {
        if let project = SidebarRow.owner(of: model.selected, in: model) { model.moveProject(project, by: offset) }
        return .handled
    }

    /// Writing `isFocused = false` here would resign the terminal too, so the terminal takes the keys and SwiftUI follows.
    private func leave(to space: Space) {
        guard space != model.selected else { return model.focusTerminal() }
        model.sidebarHasFocus = false
        model.run(.selectSpace, ["space": space.argument])
    }
}

private struct ProjectRow: View {
    let project: Project
    let isMissing: Bool

    var body: some View {
        Label(project.name, systemImage: isMissing ? "exclamationmark.triangle" : "folder")
            .bold()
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

/// The folder name, and below it the branch with the status of its pull request, as Orca shows them.
private struct WorktreeRowView: View {
    let row: WorktreeRow
    let model: WorkspaceModel

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.name)
                    .foregroundStyle(isDimmed ? .secondary : .primary)
                HStack(spacing: 6) {
                    Text(row.isDeleting ? "Deleting…" : row.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if row.isDeleting {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let pullRequest = row.pullRequest {
                        PullRequestBadge(pullRequest: pullRequest, space: .worktree(row.path), model: model)
                    }
                }
            }
        } icon: {
            Image(systemName: row.isMissing ? "exclamationmark.triangle" : "arrow.triangle.branch")
                .foregroundStyle(isDimmed ? .secondary : .primary)
        }
        .padding(.vertical, 6)
        .help(help)
    }

    private var isDimmed: Bool {
        row.isMissing || row.isDeleting
    }

    private var help: String {
        if row.isDeleting { return "Kelpie is deleting this worktree." }
        return row.isMissing ? "The folder of this worktree is missing." : "\(row.detail)\n\(row.path)"
    }
}

private struct OpenPullRequestButton: View {
    let row: SidebarRow
    let model: WorkspaceModel

    var body: some View {
        if let pullRequest = row.pullRequest, let space = row.space {
            Button(pullRequest.openTitle) {
                model.run(.openPullRequest, ["space": space.argument])
            }
        }
    }
}

private struct RemoveProjectButton: View {
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        Button(CommandDescriptor.removeProject.title) {
            model.removeProject(project.id)
        }
    }
}

private struct DeleteWorktreeButton: View {
    let path: String
    let model: WorkspaceModel

    var body: some View {
        Button(CommandDescriptor.deleteWorktree.title, role: .destructive) {
            model.deleteWorktree(path)
        }
    }
}
