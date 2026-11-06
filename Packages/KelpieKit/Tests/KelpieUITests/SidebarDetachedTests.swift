import CoreGraphics
import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarDetachedTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)
    private let first = WorktreeRow(Worktree(path: "/w/app/d1", head: "1111111", branch: nil, isPrunable: false), isMissing: false)
    private let second = WorktreeRow(Worktree(path: "/w/app/d2", head: "2222222", branch: nil, isPrunable: false), isMissing: false)

    private func model(worktrees: [WorktreeRow]? = nil) -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app, notes]
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: worktrees ?? [first, feature, second])]
        return model
    }

    private var closedRow: SidebarRow {
        .detached(app, paths: [first.path, second.path], isExpanded: false)
    }

    // Catches: detached worktrees listed among the branches instead of folded behind one closed row
    @Test func aProjectEndsWithOneClosedDetachedRowAfterItsBranches() {
        #expect(SidebarRow.rows(for: model(), collapsed: []) == [
            .header(app, isExpanded: true, isBusy: false),
            .base(app, label: "main", pullRequest: nil),
            .worktree(feature),
            closedRow,
            .project(notes, isMissing: false),
        ])
    }

    // Catches: an empty Detached row on every project
    @Test func aProjectWithoutDetachedWorktreesShowsNoDetachedRow() {
        let rows = SidebarRow.rows(for: model(worktrees: [feature]), collapsed: [])

        #expect(!rows.contains { $0.id == "detached-1" })
    }

    // Catches: an open row that hides its worktrees, or a closed project that still shows the row
    @Test func anOpenRowIsFollowedByItsWorktreesAndAClosedProjectHidesIt() {
        let model = model()

        #expect(SidebarRow.rows(for: model, collapsed: [], openDetached: [app.id]).suffix(4) == [
            .detached(app, paths: [first.path, second.path], isExpanded: true),
            .worktree(first),
            .worktree(second),
            .project(notes, isMissing: false),
        ])
        #expect(SidebarRow.rows(for: model, collapsed: [app.id], openDetached: [app.id]) == [
            .header(app, isExpanded: false, isBusy: false),
            .project(notes, isMissing: false),
        ])
    }

    // Catches: the activity order pulling a waiting detached worktree out of its row, or the row counting hidden worktrees
    @Test func theActivityOrderFoldsAWaitingDetachedWorktreeAfterADoneBase() {
        let model = model()
        model.projectOrder = .activity
        model.agents = [.project(app.id): [agent(.done, at: 2000)], .worktree(second.path): [agent(.waiting, at: 1000)]]

        #expect(SidebarRow.rows(for: model, collapsed: []) == [
            .header(app, isExpanded: true, isBusy: false),
            .base(app, label: "main", pullRequest: nil),
            .detached(app, paths: [second.path], isExpanded: false),
        ])
    }

    // Catches: a Detached row inside a list of spaces, where it has no project to close
    @Test(arguments: [SidebarGrouping.none, .status, .pullRequest])
    func groupingsOutsideTheTreeListDetachedSpacesLastWithoutARow(grouping: SidebarGrouping) {
        let model = model()
        model.groupBy = grouping

        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(!rows.contains { $0.id == "detached-1" })
        #expect(rows.compactMap(\.space) == [.project(app.id), .worktree(feature.path), .worktree(first.path), .worktree(second.path), .project(notes.id)])
    }

    // Catches: the gap before the next project landing above the Detached row, which would split it from its project
    @Test func theProjectGapComesAfterTheDetachedRow() {
        #expect(SidebarRow.spaced(in: SidebarRow.rows(for: model(), collapsed: [])) == ["project-2"])
        #expect(SidebarRow.spaced(in: SidebarRow.rows(for: model(), collapsed: [], openDetached: [app.id])) == ["project-2"])
    }

    // Catches: a closed row whose agents vanish from sight, or an open row repeating the states its worktrees show
    @Test func aClosedRowShowsTheMostUrgentStateOfItsWorktrees() {
        let model = model()
        model.agents = [.worktree(first.path): [agent(.running, at: 1000)], .worktree(second.path): [agent(.waiting, at: 1000)]]

        #expect(model.rowState(of: closedRow) == .waiting)
        #expect(model.rowState(of: .detached(app, paths: [first.path], isExpanded: false)) == .running)
        #expect(model.rowState(of: .detached(app, paths: [first.path, second.path], isExpanded: true)) == nil)
    }

    /// A toggle that captured the state at render time would close twice on two quick clicks.
    @Test func aDetachedToggleReadsTheCurrentStateSoTwoTogglesEndWhereTheyStarted() {
        let model = model()

        model.toggleDetached(app.id)
        #expect(model.openDetached == [app.id])
        model.toggleDetached(app.id)
        #expect(model.openDetached.isEmpty)
        #expect(model.collapsed.isEmpty)
    }

    // Catches: Left or Right on a Detached row closing the whole project, or a project fold opening its Detached row
    @Test func eachFoldTogglesOnlyItsOwnState() {
        let model = model()

        model.toggle(SidebarFold.detached(app.id))
        #expect(model.openDetached == [app.id] && model.collapsed.isEmpty)
        model.toggle(SidebarFold.project(app.id))
        #expect(model.openDetached == [app.id] && model.collapsed == [app.id])
    }

    // Catches: the row offering a space, a drag, a badge or a menu that belongs to a worktree
    @Test func theDetachedRowIsAChildThatOnlyOpensAndCloses() {
        let open = SidebarRow.detached(app, paths: [first.path], isExpanded: true)

        #expect(closedRow.id == "detached-1")
        #expect(closedRow.isChild && closedRow.isHeader)
        #expect(closedRow.space == nil && closedRow.movable == nil && closedRow.pullRequest == nil && closedRow.jiraIssue == nil)
        #expect(closedRow.accessibilityValue == "Collapsed")
        #expect(open.accessibilityValue == "Expanded")
    }

    private var rebasing: WorktreeRow {
        WorktreeRow(Worktree(path: "/w/app/rebase", head: "3333333", branch: nil, rebasing: "topic", isPrunable: false), isMissing: false)
    }

    private var notesDetached: WorktreeRow {
        WorktreeRow(Worktree(path: "/w/notes/d", head: "4444444", branch: nil, isPrunable: false), isMissing: false)
    }

    private func twoProjects() -> WorkspaceModel {
        let model = model()
        let notesBase = Worktree(path: "/work/notes", head: "abc1234", branch: "main", isPrunable: false)
        model.repositories[notes.id] = RepositoryRows(base: notesBase, worktrees: [notesDetached])
        return model
    }

    // Catches: a worktree stopped in a rebase folding into Detached instead of staying with its branch
    @Test func aRebasingWorktreeStaysAmongTheBranchesOutsideTheDetachedRow() {
        let rows = SidebarRow.rows(for: model(worktrees: [feature, rebasing, first]), collapsed: [], openDetached: [app.id])

        #expect(rows.prefix(6).map(\.id) == ["project-1", "base-1", "worktree-/w/app/feature", "worktree-/w/app/rebase", "detached-1", "worktree-/w/app/d1"])
    }

    // Catches: the open state of one project's Detached row leaking to another project, or two rows sharing an ID
    @Test func theOpenStateBelongsToOneProject() {
        let rows = SidebarRow.rows(for: twoProjects(), collapsed: [], openDetached: [notes.id])

        #expect(Set(rows.map(\.id)).count == rows.count)
        #expect(rows.compactMap { row -> Bool? in if case let .detached(_, _, isExpanded) = row { isExpanded } else { nil } } == [false, true])
    }

    // Catches: a closed row that takes its state from the base or a branch worktree instead of its own worktrees
    @Test func aClosedRowIgnoresTheAgentsOfTheBaseAndTheBranches() {
        let model = model()
        model.agents = [
            .project(app.id): [agent(.waiting, at: 1000)],
            .worktree(feature.path): [agent(.running, at: 1000)],
            .worktree(first.path): [agent(.done, at: 1000)],
            .worktree(second.path): [agent(.idle, at: 2000)],
        ]
        let row = SidebarRow.rows(for: model, collapsed: []).first { $0.id == "detached-1" }

        #expect(row.flatMap(model.rowState(of:)) == .done)
    }

    // Catches: the state report listing a waiting detached space before the branches while the tree puts it last
    @Test func theReportedActivityOrderMatchesTheTreeWithItsDetachedSpacesLast() {
        let model = model()
        model.projectOrder = .activity
        model.agents = [.worktree(first.path): [agent(.waiting, at: 1000)], .worktree(feature.path): [agent(.running, at: 1000)]]
        let tree = SidebarRow.rows(for: model, collapsed: [], openDetached: [app.id]).compactMap { $0.space?.argument }

        #expect(model.sidebarGroups.first?.spaces == tree)
    }

    // Catches: the drag group of a project ending above its open Detached worktrees, which would put a drop slot inside it
    @Test func theDragGroupRunsToTheLastOpenDetachedWorktree() throws {
        let rows = SidebarRow.rows(for: twoProjects(), collapsed: [], openDetached: [app.id])
        let frames = Dictionary(uniqueKeysWithValues: rows.enumerated().map { index, row in
            (row.id, CGRect(x: 0, y: index * 10, width: 100, height: 10))
        })
        let notesIndex = try #require(rows.firstIndex { $0.id == "project-2" })
        let lastOfApp = CGFloat(notesIndex * 10)

        let groups = ProjectDrag.groups(of: rows, frames: frames)

        #expect(groups.count == 2)
        #expect(groups[0] == 0 ... lastOfApp)
    }

    private func shownRows(_ model: WorkspaceModel) -> [SidebarRow] {
        SidebarRow.rows(for: model, collapsed: model.collapsed, openDetached: model.openDetached)
    }

    // Catches: a Detached fold that is global, so opening one project's row opens every project's
    @Test func foldingOneDetachedRowThroughTheModelLeavesTheOtherProjectsRowClosed() {
        let model = twoProjects()

        model.toggle(SidebarFold.detached(app.id))
        let ids = shownRows(model).map(\.id)

        #expect(ids.contains("worktree-/w/app/d1"))
        #expect(!ids.contains("worktree-/w/notes/d"))
        #expect(ids.contains("detached-2"))
    }

    // Catches: a second fold that does not close the row again
    @Test func twoDetachedFoldsRestoreTheRowsOfTheClosedState() {
        let model = model()
        let before = shownRows(model)

        model.toggle(SidebarFold.detached(app.id))
        #expect(shownRows(model) != before)
        model.toggle(SidebarFold.detached(app.id))
        #expect(shownRows(model) == before)
    }

    // Catches: a highlight that stays on the Detached row after it opens over the selected worktree
    @Test func theHighlightMovesBetweenTheRowAndTheWorktreeAsTheRowFolds() {
        let model = model()
        model.selected = .worktree(first.path)
        func highlighted() -> String? {
            SidebarRow.highlighted(model.selected, in: shownRows(model), model: model)
        }

        #expect(highlighted() == "detached-1")
        model.toggle(SidebarFold.detached(app.id))
        #expect(highlighted() == "worktree-/w/app/d1")
        model.toggle(SidebarFold.detached(app.id))
        #expect(highlighted() == "detached-1")
    }

    // Catches: Left and Right returning a fold that never closes or reopens the Detached row once applied
    @Test func rightAndLeftOnADetachedWorktreeOpenThenCloseItsRowThroughTheModel() throws {
        let model = model()
        model.selected = .worktree(first.path)

        let open = try #require(SidebarRow.expanding(model.selected, in: shownRows(model), model: model))
        #expect(open == .detached(app.id))
        model.toggle(open)
        #expect(SidebarRow.expanding(model.selected, in: shownRows(model), model: model) == nil)
        let close = try #require(SidebarRow.collapsing(model.selected, in: shownRows(model), model: model))
        #expect(close == .detached(app.id))
        model.toggle(close)
        #expect(shownRows(model).contains { $0.id == "detached-1" && $0 == closedRow })
        #expect(SidebarRow.collapsing(.worktree(feature.path), in: shownRows(model), model: model) == .project(app.id))
    }

    private func agent(_ state: AgentState, at seconds: Double) -> AgentLine {
        let status = AgentStatus(
            kind: AgentKind(rawValue: "claude"),
            state: state,
            since: Date(timeIntervalSince1970: seconds),
            processID: 1,
            agentSession: "s",
        )
        return AgentLine(terminal: TerminalID(rawValue: 1), title: "work", status: status)
    }
}

@MainActor
struct ReportedDetachedOrderTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let lib = Project(id: ProjectID(rawValue: 2), name: "lib", folder: "/work/lib")
    private let epoch = Date(timeIntervalSince1970: 1_000_000)

    private func status(_ state: AgentState, _ age: TimeInterval) -> [AgentLine] {
        let status = AgentStatus(kind: AgentKind(rawValue: "claude"), state: state, since: epoch.addingTimeInterval(age), processID: 1, agentSession: "s")
        return [AgentLine(terminal: TerminalID(rawValue: Int(age) + 100), title: "t", status: status)]
    }

    private func worktree(_ path: String, branch: String? = nil, rebasing: String? = nil) -> Worktree {
        Worktree(path: path, head: "abcdef1234567", branch: branch, rebasing: rebasing, isPrunable: false)
    }

    private func model(order: ProjectOrder, group: SidebarGrouping = .project, selected: Space = .scratchpad) -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app, lib]
        model.projectOrder = order
        model.groupBy = group
        model.selected = selected
        let appBase = worktree("/work/app", branch: "main")
        let appRows = [
            worktree("/wt/app-d1"),
            worktree("/wt/app-feature", branch: "feature"),
            worktree("/wt/app-rebase", rebasing: "refs/heads/topic"),
            worktree("/wt/app-d2"),
        ].map { WorktreeRow($0, isMissing: false) }
        let libBase = worktree("/work/lib", branch: "main")
        let libRows = [
            worktree("/wt/lib-d3"),
            worktree("/wt/lib-b", branch: "b"),
        ].map { WorktreeRow($0, isMissing: false) }
        model.repositories = [
            app.id: RepositoryRows(base: appBase, worktrees: appRows),
            lib.id: RepositoryRows(base: libBase, worktrees: libRows),
        ]
        model.agents = [
            .worktree("/wt/app-d1"): status(.waiting, 50),
            .worktree("/wt/app-d2"): status(.running, 40),
            .worktree("/wt/app-rebase"): status(.running, 30),
            .worktree("/wt/lib-d3"): status(.waiting, 20),
            .worktree("/wt/lib-b"): status(.running, 10),
        ]
        return model
    }

    private func treeOrder(of model: WorkspaceModel) -> [String: [String]] {
        var result: [String: [String]] = [:]
        var current: String?
        let open = Set(model.projects.map(\.id))
        for row in SidebarRow.rows(for: model, collapsed: [], openDetached: open) {
            switch row {
            case let .header(project, _, _):
                current = "project-\(project.id.rawValue)"
                result[current ?? ""] = []
            case .base, .worktree:
                if let current, let argument = row.space?.argument { result[current, default: []].append(argument) }
            default:
                break
            }
        }
        return result
    }

    @Test(
        "Catches: the reported order lists a ranked detached space before branch spaces the tree shows first, under any sort",
        arguments: ProjectOrder.allCases,
    )
    func reportedOrderMatchesTreeForEverySort(order: ProjectOrder) {
        let model = model(order: order)
        let tree = treeOrder(of: model)
        let groups = model.sidebarGroups
        #expect(Set(groups.map(\.id)) == Set(tree.keys))
        for group in groups {
            let expected = tree[group.id] ?? []
            #expect(group.spaces.filter { expected.contains($0) } == expected, "\(order) \(group.id)")
        }
    }

    @Test("Catches: a rebasing worktree, which the tree keeps among the branches, is pushed behind the detached ones")
    func rebasingWorktreeStaysAmongBranches() throws {
        let model = model(order: .activity)
        let app = try #require(model.sidebarGroups.first { $0.id == "project-1" })
        let rebase = try #require(app.spaces.firstIndex(of: "/wt/app-rebase"))
        let firstDetached = try #require(app.spaces.firstIndex(of: "/wt/app-d1"))
        let secondDetached = try #require(app.spaces.firstIndex(of: "/wt/app-d2"))
        #expect(rebase < firstDetached && rebase < secondDetached)
    }

    @Test("Catches: the selected detached space, pinned by Agent Activity, escapes the Detached row at the end")
    func pinnedDetachedSpaceStaysLast() throws {
        let model = model(order: .activity, selected: .worktree("/wt/app-d2"))
        let app = try #require(model.sidebarGroups.first { $0.id == "project-1" })
        #expect(Array(app.spaces.suffix(2)) == ["/wt/app-d1", "/wt/app-d2"] || Array(app.spaces.suffix(2)) == ["/wt/app-d2", "/wt/app-d1"])
        #expect(app.spaces.first == "/wt/app-rebase")
    }

    @Test("Catches: the detached split leaks into groupings other than project and reorders a status group")
    func statusGroupingKeepsItsOwnOrder() throws {
        let model = model(order: .activity, group: .status)
        model.agents[.worktree("/wt/app-feature")] = status(.waiting, 5)
        model.agents[.worktree("/wt/app-d1")] = status(.waiting, 50)
        let expected = model.shownGroups.map { SidebarGroupSnapshot(id: $0.group.id, spaces: $0.spaces.map(\.argument)) }
        #expect(model.sidebarGroups == expected)
        let waiting = try #require(model.sidebarGroups.first { $0.id == "agents-waiting" })
        let firstDetached = try #require(waiting.spaces.firstIndex(of: "/wt/app-d1"))
        let feature = try #require(waiting.spaces.firstIndex(of: "/wt/app-feature"))
        #expect(firstDetached < feature)
    }
}
