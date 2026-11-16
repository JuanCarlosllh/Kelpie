import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarRowTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)

    private func model(listing: Bool) -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app, notes]
        if listing {
            model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature])]
        }
        return model
    }

    @Test func aProjectOutsideGitIsOneSelectableRow() {
        #expect(SidebarRow.rows(for: model(listing: false), collapsed: []) == [
            .project(app, isMissing: false),
            .project(notes, isMissing: false),
        ])
    }

    @Test func aGitProjectIsAHeaderWithItsBaseAndWorktreesBelowIt() {
        #expect(SidebarRow.rows(for: model(listing: true), collapsed: []) == [
            .header(app, isExpanded: true, isBusy: false),
            .base(app, label: "main", pullRequest: nil),
            .worktree(feature),
            .project(notes, isMissing: false),
        ])
    }

    @Test func theBaseRowCarriesThePullRequestOfTheProjectBranch() {
        let model = model(listing: true)
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature], pullRequests: ["main": pullRequest(4)])]

        #expect(SidebarRow.rows(for: model, collapsed: []).contains(.base(app, label: "main", pullRequest: pullRequest(4))))
    }

    @Test func onlyBaseAndWorktreeRowsOfferAPullRequest() {
        let found = WorktreeRow(
            Worktree(path: "/w/app/x", head: "def5678", branch: "x", isPrunable: false),
            isMissing: false,
            pullRequests: ["x": pullRequest(3)],
        )

        #expect(SidebarRow.base(app, label: "main", pullRequest: pullRequest(4)).pullRequest == pullRequest(4))
        #expect(SidebarRow.worktree(found).pullRequest == pullRequest(3))
        #expect(SidebarRow.worktree(feature).pullRequest == nil)
        #expect(SidebarRow.header(app, isExpanded: true, isBusy: false).pullRequest == nil)
    }

    @Test func aBranchRowTellsVoiceOverTheStatusOfItsPullRequest() {
        let found = WorktreeRow(
            Worktree(path: "/w/app/x", head: "def5678", branch: "x", isPrunable: false),
            isMissing: false,
            pullRequests: ["x": pullRequest(12, checks: .failure)],
        )

        #expect(SidebarRow.worktree(found).accessibilityValue == "Pull request 12, checks failing")
        #expect(SidebarRow.base(app, label: "main", pullRequest: pullRequest(4)).accessibilityValue == "Pull request 4, ready to merge")
        #expect(SidebarRow.worktree(feature).accessibilityValue == "")
        #expect(SidebarRow.header(app, isExpanded: false, isBusy: false).accessibilityValue == "Collapsed")
    }

    /// A localized title would group the number by the user's locale, as in #2.756.
    @Test func theOpenPullRequestTitleKeepsTheNumberAsGitHubWritesIt() {
        #expect(pullRequest(2756).openTitle == "Open Pull Request #2756")
    }

    @Test func aCollapsedProjectShowsOnlyItsHeader() {
        #expect(SidebarRow.rows(for: model(listing: true), collapsed: [app.id]) == [
            .header(app, isExpanded: false, isBusy: false),
            .project(notes, isMissing: false),
        ])
    }

    @Test func everyProjectAfterTheFirstStartsWithAGapSoTheirCardsNeverTouch() {
        let open = SidebarRow.rows(for: model(listing: true), collapsed: [])
        let openSecond = [.project(notes, isMissing: false)] + open.dropLast()

        #expect(SidebarRow.spaced(in: open) == ["project-2"])
        #expect(SidebarRow.spaced(in: openSecond) == ["project-1"])
    }

    @Test func closedProjectsAreSeparateCardsAndTheFirstRowNeverMovesDown() {
        let rows = SidebarRow.rows(for: model(listing: true), collapsed: [app.id])

        #expect(SidebarRow.spaced(in: rows) == ["project-2"])
    }

    @Test func aProjectKeepsItsRowWhenGitListsItSoTheSidebarOnlyInsertsRowsBelowIt() {
        let before = SidebarRow.rows(for: model(listing: false), collapsed: []).map(\.id)
        let after = SidebarRow.rows(for: model(listing: true), collapsed: []).map(\.id)

        #expect(before.first == after.first)
        #expect(after.filter { !before.contains($0) }.count == 2)
    }

    @Test func anOpenHeaderOnlyTogglesSoTheKeyboardSkipsIt() {
        let rows = SidebarRow.rows(for: model(listing: true), collapsed: [])

        #expect(SidebarRow.stops(in: rows).map(\.space) == [.orchestrator, .scratchpad, .project(app.id), .worktree(feature.path), .project(notes.id)])
    }

    @Test func aWorktreeBeingDeletedIsNoStopAndTellsVoiceOverWhy() {
        let doomed = WorktreeRow(
            Worktree(path: "/w/app/doomed", head: "def5678", branch: "doomed", isPrunable: false),
            isMissing: false,
            isDeleting: true,
            pullRequests: ["doomed": pullRequest(9)],
        )
        let model = model(listing: true)
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature, doomed])]
        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(SidebarRow.stops(in: rows).map(\.space) == [.orchestrator, .scratchpad, .project(app.id), .worktree(feature.path), .project(notes.id)])
        #expect(SidebarRow.worktree(doomed).isDeleting)
        #expect(!SidebarRow.worktree(feature).isDeleting)
        #expect(SidebarRow.worktree(doomed).accessibilityValue == "Deleting")
    }

    @Test func aClosedHeaderIsTheOnlyWayToReachItsProjectSoItIsAStop() {
        let rows = SidebarRow.rows(for: model(listing: true), collapsed: [app.id])

        #expect(SidebarRow.stops(in: rows).map(\.id) == [SidebarRow.orchestratorID, SidebarRow.scratchpadID, "project-1", "project-2"])
    }

    @Test(arguments: [
        (Space.scratchpad, [Int](), SidebarRow.scratchpadID),
        (.orchestrator, [], SidebarRow.orchestratorID),
        (.project(ProjectID(rawValue: 1)), [], "base-1"),
        (.worktree("/w/app/feature"), [], "worktree-/w/app/feature"),
        (.worktree("/w/app/feature"), [1], "project-1"),
        (.project(ProjectID(rawValue: 1)), [1], "project-1"),
    ])
    func aHiddenSelectionHighlightsTheHeaderThatHidesIt(selected: Space, collapsed: [Int], expected: String) {
        let model = model(listing: true)
        let rows = SidebarRow.rows(for: model, collapsed: Set(collapsed.map(ProjectID.init(rawValue:))))

        #expect(SidebarRow.highlighted(selected, in: rows, model: model) == expected)
    }

    @Test func upAndDownWalkTheStopsAndStopAtTheEnds() {
        let model = model(listing: true)
        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(SidebarRow.moving(1, from: .scratchpad, in: rows, model: model) == .project(app.id))
        #expect(SidebarRow.moving(-1, from: .project(notes.id), in: rows, model: model) == .worktree(feature.path))
        #expect(SidebarRow.moving(-1, from: .scratchpad, in: rows, model: model) == .orchestrator)
        #expect(SidebarRow.moving(-1, from: .orchestrator, in: rows, model: model) == nil)
        #expect(SidebarRow.moving(1, from: .project(notes.id), in: rows, model: model) == nil)
    }

    @Test func downFromAWorktreeInAClosedProjectLeavesTheProject() {
        let model = model(listing: true)
        let rows = SidebarRow.rows(for: model, collapsed: [app.id])

        #expect(SidebarRow.moving(1, from: .worktree(feature.path), in: rows, model: model) == .project(notes.id))
    }

    @Test func leftClosesTheProjectOfAChildRowAndRightOpensIt() {
        let model = model(listing: true)
        let open = SidebarRow.rows(for: model, collapsed: [])
        let closed = SidebarRow.rows(for: model, collapsed: [app.id])

        #expect(SidebarRow.collapsing(.worktree(feature.path), in: open, model: model) == .project(app.id))
        #expect(SidebarRow.collapsing(.project(app.id), in: open, model: model) == .project(app.id))
        #expect(SidebarRow.collapsing(.worktree(feature.path), in: closed, model: model) == nil)
        #expect(SidebarRow.expanding(.worktree(feature.path), in: closed, model: model) == .project(app.id))
        #expect(SidebarRow.expanding(.project(app.id), in: open, model: model) == nil)
    }

    /// A toggle that captured the state at render time would collapse twice on two quick clicks.
    @Test func aToggleReadsTheCurrentStateSoTwoTogglesEndWhereTheyStarted() {
        let model = model(listing: true)

        model.toggle(app.id)
        #expect(model.collapsed == [app.id])
        model.toggle(app.id)
        #expect(model.collapsed.isEmpty)
    }

    @Test(arguments: [Space.scratchpad, .project(ProjectID(rawValue: 2))])
    func leftAndRightIgnoreRowsWithoutWorktrees(selected: Space) {
        let model = model(listing: true)
        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(SidebarRow.collapsing(selected, in: rows, model: model) == nil)
        #expect(SidebarRow.expanding(selected, in: rows, model: model) == nil)
    }

    @Test func moveUpAndDownTakeTheNeighbourPlaceAndStopAtTheEnds() {
        let projects = [app.id, notes.id]

        #expect(SidebarRow.index(moving: app.id, by: 1, in: projects) == 1)
        #expect(SidebarRow.index(moving: notes.id, by: -1, in: projects) == 0)
        #expect(SidebarRow.index(moving: app.id, by: -1, in: projects) == nil)
        #expect(SidebarRow.index(moving: notes.id, by: 1, in: projects) == nil)
        #expect(SidebarRow.index(moving: ProjectID(rawValue: 9), by: 1, in: projects) == nil)
    }

    /// Option-Up and Option-Down move the project of whichever of its rows is selected.
    @Test func theKeysMoveTheProjectThatOwnsTheSelectedRow() {
        let model = model(listing: true)

        #expect(SidebarRow.owner(of: .worktree(feature.path), in: model) == app.id)
        #expect(SidebarRow.owner(of: .project(notes.id), in: model) == notes.id)
        #expect(SidebarRow.owner(of: .scratchpad, in: model) == nil)
    }

    @Test func onlyProjectAndHeaderRowsCanBeDragged() {
        #expect(SidebarRow.rows(for: model(listing: true), collapsed: []).map(\.movable?.id) == [app.id, nil, nil, notes.id])
    }

    @Test func sortingByNameMovesEachProjectWithItsRows() {
        let model = model(listing: true)
        model.projects = [notes, app]
        model.projectOrder = .name

        #expect(SidebarRow.rows(for: model, collapsed: []) == [
            .header(app, isExpanded: true, isBusy: false),
            .base(app, label: "main", pullRequest: nil),
            .worktree(feature),
            .project(notes, isMissing: false),
        ])
    }

    @Test func theActivityOrderListsOnlyRowsWithAgentsAndPutsAWaitingWorktreeAboveADoneBase() {
        let model = model(listing: true)
        model.projectOrder = .activity
        model.agents = [.project(app.id): [agent(.done, at: 2000)], .worktree(feature.path): [agent(.waiting, at: 1000)]]

        #expect(SidebarRow.rows(for: model, collapsed: []) == [
            .header(app, isExpanded: true, isBusy: false),
            .worktree(feature),
            .base(app, label: "main", pullRequest: nil),
        ])
    }

    @Test func theActivityOrderKeepsTheSelectionAndADeletingWorktreeWhichHaveNoAgents() {
        let doomed = WorktreeRow(Worktree(path: "/w/app/doomed", head: "def5678", branch: "doomed", isPrunable: false), isMissing: false, isDeleting: true)
        let model = model(listing: true)
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature, doomed])]
        model.projectOrder = .activity
        model.selected = .project(notes.id)

        #expect(SidebarRow.rows(for: model, collapsed: []) == [
            .header(app, isExpanded: true, isBusy: false),
            .worktree(doomed),
            .project(notes, isMissing: false),
        ])
    }

    @Test func groupingByStatusPutsAHeaderAboveEachGroupThatKeysAndSpacingSkip() {
        let model = model(listing: true)
        model.groupBy = .status
        model.agents = [.worktree(feature.path): [agent(.waiting, at: 1000)]]
        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(rows == [
            .group(.agents(.waiting), count: 1),
            .worktree(feature),
            .group(.agents(nil), count: 2),
            .base(app, label: "main", pullRequest: nil),
            .project(notes, isMissing: false),
        ])
        #expect(SidebarRow.stops(in: rows).map(\.space) == [.orchestrator, .scratchpad, .worktree(feature.path), .project(app.id), .project(notes.id)])
        #expect(SidebarRow.spaced(in: rows, byProject: false) == ["group-agents-none"])
    }

    @Test func noGroupingListsEverySpaceWithoutHeadersOrGapsEvenForACollapsedProject() {
        let model = model(listing: true)
        model.groupBy = .none
        let rows = SidebarRow.rows(for: model, collapsed: [app.id])

        #expect(rows == [.base(app, label: "main", pullRequest: nil), .worktree(feature), .project(notes, isMissing: false)])
        #expect(SidebarRow.spaced(in: rows, byProject: false).isEmpty)
    }

    /// Rows from different projects mix, so a base goes by its project's name and Name sorts by what the row shows.
    @Test func theFactsTitleABaseByItsProjectAndAWorktreeByItsFolderAndCarryTheirPullRequests() {
        let model = model(listing: true)
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature], pullRequests: ["main": pullRequest(4)])]

        #expect(model.spaceFacts.map(\.title) == ["app", "feature", "notes"])
        #expect(model.spaceFacts.map(\.pullRequest) == [pullRequest(4).status, nil, nil])
        #expect(model.spaceFacts.map(\.project) == [app.id, app.id, notes.id])
    }

    @Test func onlyProjectGroupingWithManualSortCanReorder() {
        let model = model(listing: true)
        #expect(model.canReorder)
        model.groupBy = .status
        #expect(!model.canReorder)
        model.groupBy = .project
        model.projectOrder = .name
        #expect(!model.canReorder)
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
