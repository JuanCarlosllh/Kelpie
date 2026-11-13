import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarSelectionTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let one = WorktreeRow(Worktree(path: "/w/app/one", head: "1111111", branch: "one", isPrunable: false), isMissing: false)
    private let two = WorktreeRow(Worktree(path: "/w/app/two", head: "2222222", branch: "two", isPrunable: false), isMissing: false)
    private let three = WorktreeRow(Worktree(path: "/w/notes/three", head: "3333333", branch: "three", isPrunable: false), isMissing: false)

    private func model() -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app, notes]
        model.repositories = [
            app.id: RepositoryRows(base: Worktree(path: app.folder, head: "aaaaaaa", branch: "main", isPrunable: false), worktrees: [one, two]),
            notes.id: RepositoryRows(base: Worktree(path: notes.folder, head: "bbbbbbb", branch: "main", isPrunable: false), worktrees: [three]),
        ]
        return model
    }

    private func rows(_ model: WorkspaceModel) -> [SidebarRow] {
        SidebarRow.rows(for: model, collapsed: [])
    }

    // Catches: Command-click on a second worktree leaves out the selected one, as Finder never does
    @Test func commandClickAddsTheSelectedWorktreeFirst() {
        let model = model()
        model.selected = .worktree(one.path)

        model.mark(three.path, extending: false, in: rows(model))

        #expect(model.sidebarSelection.marked(in: rows(model)) == [one.path, three.path])
    }

    // Catches: Command-click on a marked worktree adds it again instead of unmarking it
    @Test func commandClickOnAMarkedWorktreeUnmarksIt() {
        let model = model()
        model.selected = .worktree(one.path)
        model.mark(two.path, extending: false, in: rows(model))

        model.mark(one.path, extending: false, in: rows(model))

        #expect(model.sidebarSelection.marked(in: rows(model)) == [two.path])
    }

    // Catches: a Shift-click range that marks a base row or a project header, which no deletion can take
    @Test func shiftClickMarksOnlyTheWorktreesBetweenTheSelectionAndTheClick() {
        let model = model()
        model.selected = .project(app.id)

        model.mark(three.path, extending: true, in: rows(model))

        #expect(model.sidebarSelection.marked(in: rows(model)) == [one.path, two.path, three.path])
    }

    // Catches: a second Shift-click that starts its range at the first click instead of the anchor
    @Test func aSecondShiftClickKeepsTheAnchor() {
        let model = model()
        model.selected = .worktree(two.path)
        model.mark(three.path, extending: true, in: rows(model))

        model.mark(one.path, extending: true, in: rows(model))

        #expect(model.sidebarSelection.marked(in: rows(model)) == [one.path, two.path, three.path])
    }

    // Catches: Command-Delete deleting a worktree that a collapsed project hides
    @Test func aHiddenMarkedWorktreeIsNotDeleted() {
        let model = model()
        model.selected = .worktree(one.path)
        model.mark(three.path, extending: false, in: rows(model))

        #expect(model.deletionTargets(in: SidebarRow.rows(for: model, collapsed: [notes.id])) == [one.path])
    }

    // Catches: Command-Delete on a base row deleting nothing silently or the project itself
    @Test func withoutMarksCommandDeleteTakesOnlyASelectedWorktree() {
        let model = model()
        model.selected = .worktree(two.path)
        #expect(model.deletionTargets(in: rows(model)) == [two.path])

        model.selected = .project(app.id)
        #expect(model.deletionTargets(in: rows(model)) == [])
    }
}
