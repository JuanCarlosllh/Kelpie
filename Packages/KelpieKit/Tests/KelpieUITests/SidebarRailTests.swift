import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarRailTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app", color: .teal)
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)

    private func model() -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app, notes]
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature])]
        return model
    }

    @Test func theRowsOfAProjectHangOffARailInItsColorAndItsHeaderStandsOutsideIt() {
        let rows = SidebarRow.rows(for: model(), collapsed: [])

        #expect(SidebarRow.rails(in: rows) == [
            "base-1": ProjectRail(color: .teal),
            "worktree-/w/app/feature": ProjectRail(color: .teal),
        ])
    }

    /// A project without a colour still groups its rows, so its rail is drawn in a neutral tone.
    @Test func aProjectWithoutAColorStillHasARail() {
        var plain = app
        plain.color = nil
        let rows: [SidebarRow] = [.header(plain, isExpanded: true, isBusy: false), .worktree(feature)]

        #expect(SidebarRow.rails(in: rows) == ["worktree-/w/app/feature": ProjectRail(color: nil)])
    }

    @Test func aClosedProjectShowsNoRail() {
        #expect(SidebarRow.rails(in: SidebarRow.rows(for: model(), collapsed: [app.id])).isEmpty)
    }
}
