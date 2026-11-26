import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarCompanionsTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)
    private let fix = WorktreeRow(Worktree(path: "/w/app/fix", head: "fed8765", branch: "fix", isPrunable: false), isMissing: false)

    private var home: Space {
        .worktree(feature.path)
    }

    private func model(query: String? = nil, closed: Bool = false) -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app]
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature, fix])]
        let line = CompanionLine(
            home: home, homeFolder: feature.path, folder: "/w/deploy/x", space: .worktree("/w/deploy/x"), project: "deploy", color: .teal,
            checkout: "ACME-7/deploy", pullRequest: nil, edited: Date(),
        )
        model.companions = [home: [line]]
        model.closedCompanions = closed ? [feature.path] : []
        model.sidebarSearch = SidebarSearch(query ?? "")
        return model
    }

    private func rows(of model: WorkspaceModel) -> [SidebarRow] {
        SidebarRow.rows(for: model, collapsed: [])
    }

    // Catches: Left closing the whole project while the selected row still shows its open companions
    @Test func leftClosesTheOpenCompanionsBeforeTheProject() {
        let open = model()
        #expect(SidebarRow.collapsing(home, in: rows(of: open), model: open) == .companions(home))
        let closed = model(closed: true)
        #expect(SidebarRow.collapsing(home, in: rows(of: closed), model: closed) == .project(app.id))
    }

    // Catches: Right doing nothing on a row whose companions the user folded away
    @Test func rightOpensClosedCompanionsAndNothingElseOnARowWithoutThem() {
        let closed = model(closed: true)
        #expect(SidebarRow.expanding(home, in: rows(of: closed), model: closed) == .companions(home))
        let open = model()
        #expect(SidebarRow.expanding(home, in: rows(of: open), model: open) == nil)
        #expect(SidebarRow.expanding(.worktree(fix.path), in: rows(of: closed), model: closed) == nil)
    }

    // Catches: the fold remembered by space, which a base and a relaunch would not find again
    @Test func theFoldIsKeptByTheFolderOfTheHome() {
        let model = model()
        #expect(model.isCompanionFoldOpen(of: home))
        model.toggleCompanions(home)
        #expect(model.closedCompanions == [feature.path])
        #expect(!model.isCompanionFoldOpen(of: home))
        model.toggleCompanions(home)
        #expect(model.isCompanionFoldOpen(of: home))
    }

    // Catches: a search for the deploy repository missing the worktree whose agent works in it
    @Test func aHomeMatchesOnItsCompanionsProjectAndBranch() {
        #expect(SidebarRow.rows(for: model(query: "deploy"), collapsed: []) == [.header(app, isExpanded: true, isBusy: false), .worktree(feature)])
        #expect(SidebarRow.rows(for: model(query: "ACME-7"), collapsed: []).map(\.id) == ["project-1", "worktree-\(feature.path)"])
    }

    @Test func aCompanionTitleJoinsItsProjectAndCheckout() throws {
        let line = try #require(model().companions[home]?.first)
        #expect(line.title == "deploy ACME-7/deploy")
    }
}
