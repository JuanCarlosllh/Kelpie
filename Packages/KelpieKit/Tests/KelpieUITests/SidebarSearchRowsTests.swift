import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarSearchRowsTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)
    private let fix = WorktreeRow(Worktree(path: "/w/app/fix", head: "fed8765", branch: "fix", isPrunable: false), isMissing: false)
    private let first = WorktreeRow(Worktree(path: "/w/app/d1", head: "1111111", branch: nil, isPrunable: false), isMissing: false)
    private let second = WorktreeRow(Worktree(path: "/w/app/d2", head: "2222222", branch: nil, isPrunable: false), isMissing: false)

    private func model(_ query: String?) -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app, notes]
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature, first, fix, second])]
        model.sidebarSearch = SidebarSearch(query ?? "")
        return model
    }

    // Catches: a match left behind a closed project, or the header dropped above its matching worktree
    @Test func aMatchOpensItsClosedProjectAndKeepsOnlyTheMatchingRows() {
        #expect(SidebarRow.rows(for: model("feat"), collapsed: [app.id]) == [
            .header(app, isExpanded: true, isBusy: false),
            .worktree(feature),
        ])
    }

    // Catches: a search for the project that hides the rows of the project it found
    @Test func theProjectNameMatchesEveryRowOfTheProject() {
        let rows = SidebarRow.rows(for: model("app"), collapsed: [])

        #expect(rows.compactMap(\.space) == [.project(app.id), .worktree(feature.path), .worktree(fix.path), .worktree(first.path), .worktree(second.path)])
    }

    // Catches: a Detached row that stays closed over its match, or counts the worktrees the search hid
    @Test func aMatchingDetachedWorktreeShowsUnderAnOpenRowThatCountsOnlyMatches() {
        let rows = SidebarRow.rows(for: model("d2"), collapsed: [])

        #expect(rows == [
            .header(app, isExpanded: true, isBusy: false),
            .detached(app, paths: [second.path], isExpanded: true),
            .worktree(second),
        ])
    }

    @Test func aBlankQueryListsTheUsualRows() {
        #expect(SidebarRow.rows(for: model("  "), collapsed: [app.id]) == SidebarRow.rows(for: model(nil), collapsed: [app.id]))
    }

    // Catches: a group header that keeps its full count, or an empty group left on screen
    @Test func outsideTheTreeAGroupCountsItsMatchesAndAnEmptyGroupHides() {
        let model = model("fix")
        model.groupBy = .pullRequest

        #expect(SidebarRow.rows(for: model, collapsed: []) == [.group(.pullRequests(nil), count: 1), .worktree(fix)])
    }

    // Catches: state that still reports the spaces the search hid
    @Test func stateReportsOnlyTheMatchingSpaces() {
        #expect(model("notes").sidebarGroups == [SidebarGroupSnapshot(id: "project-2", spaces: ["2"])])
    }

    // Catches: arrows that land on a fixed row the search hid, or Up that reaches a hidden Control Panel
    @Test func theKeysSkipTheFixedRowsTheSearchHides() {
        let model = model("scratch")

        #expect(model.fixedRows.map(\.id) == [SidebarRow.scratchpadID])
        #expect(SidebarStop.moving(1, from: .controlPanel, in: SidebarRow.rows(for: model, collapsed: []), model: model) == .space(.scratchpad))
        #expect(SidebarStop.moving(-1, from: .space(.scratchpad), in: [], model: model) == nil)
    }

    // Catches: "app feat" finding nothing outside the tree, where no header names the project
    @Test func searchTextsIncludeTheProjectOfAWorktree() {
        #expect(model(nil).searchTexts(of: .worktree(feature)).contains("app"))
    }
}
