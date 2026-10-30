import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarRowTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: nil, isPrunable: false), isMissing: false)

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
            .header(app, isExpanded: true, isCreating: false),
            .base(app, label: "main"),
            .worktree(feature),
            .project(notes, isMissing: false),
        ])
    }

    @Test func aCollapsedProjectShowsOnlyItsHeader() {
        #expect(SidebarRow.rows(for: model(listing: true), collapsed: [app.id]) == [
            .header(app, isExpanded: false, isCreating: false),
            .project(notes, isMissing: false),
        ])
    }

    @Test func aProjectKeepsItsRowWhenGitListsItSoTheSidebarOnlyInsertsRowsBelowIt() {
        let before = SidebarRow.rows(for: model(listing: false), collapsed: []).map(\.id)
        let after = SidebarRow.rows(for: model(listing: true), collapsed: []).map(\.id)

        #expect(before.first == after.first)
        #expect(after.filter { !before.contains($0) }.count == 2)
    }
}
