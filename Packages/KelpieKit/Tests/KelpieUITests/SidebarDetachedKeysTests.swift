import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarDetachedKeysTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let feature = "/w/app/feature"
    private let first = "/w/app/d1"
    private let second = "/w/app/d2"

    private var model: WorkspaceModel {
        let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
        let rows = [Worktree(path: feature, head: "def5678", branch: "feature", isPrunable: false)]
            + [first, second].map { Worktree(path: $0, head: "1111111", branch: nil, isPrunable: false) }
        let model = WorkspaceModel()
        model.projects = [app, notes]
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: rows.map { WorktreeRow($0, isMissing: false) })]
        return model
    }

    private func rows(of model: WorkspaceModel, closedProject: Bool = false, isOpen: Bool = false) -> [SidebarRow] {
        SidebarRow.rows(for: model, collapsed: closedProject ? [app.id] : [], openDetached: isOpen ? [app.id] : [])
    }

    // Catches: a click on the Detached row doing nothing, or closing the whole project instead of the row
    @Test func aClickFoldsTheHeaderOrDetachedRowItLandsOn() {
        let rows = rows(of: model)

        #expect(rows.map(\.fold) == [.project(app.id), nil, nil, .detached(app.id), nil])
    }

    // Catches: the worktrees of an open Detached row drawn level with the branches above them
    @Test func theWorktreesOfAnOpenRowSitOneLevelDeeperThanTheBranches() {
        #expect(rows(of: model, isOpen: true).map(\.treeDepth) == [0, 1, 1, 1, 2, 2, 0])
    }

    // Catches: hidden detached worktrees that no key can reach, or an open row that takes a stop of its own
    @Test func aClosedRowIsOneStopForItsFirstWorktreeAndAnOpenRowIsNone() {
        let model = model

        #expect(SidebarRow.stops(in: rows(of: model)).map(\.id) == [
            SidebarRow.orchestratorID,
            SidebarRow.scratchpadID,
            "base-1",
            "worktree-\(feature)",
            "detached-1",
            "project-2",
        ])
        #expect(SidebarRow.stops(in: rows(of: model)).map(\.space)[4] == .worktree(first))
        #expect(SidebarRow.stops(in: rows(of: model, isOpen: true)).map(\.space) == [
            .orchestrator, .scratchpad, .project(app.id), .worktree(feature), .worktree(first), .worktree(second), .project(notes.id),
        ])
    }

    // Catches: a selection hidden in the closed row that highlights nothing, or the row lit inside a closed project
    @Test(arguments: [
        ("/w/app/d1", false, false, "detached-1"),
        ("/w/app/d2", false, false, "detached-1"),
        ("/w/app/d2", true, false, "project-1"),
        ("/w/app/d2", false, true, "worktree-/w/app/d2"),
    ])
    func aHiddenSelectionHighlightsTheRowThatHidesIt(path: String, closedProject: Bool, isOpen: Bool, expected: String) {
        let model = model

        #expect(SidebarRow.highlighted(.worktree(path), in: rows(of: model, closedProject: closedProject, isOpen: isOpen), model: model) == expected)
    }

    // Catches: Down stuck inside the closed row, or Up from the next project skipping it
    @Test func upAndDownPassOverTheClosedRow() {
        let model = model
        let rows = rows(of: model)

        #expect(SidebarRow.moving(1, from: .worktree(feature), in: rows, model: model) == .worktree(first))
        #expect(SidebarRow.moving(1, from: .worktree(second), in: rows, model: model) == .project(notes.id))
        #expect(SidebarRow.moving(-1, from: .project(notes.id), in: rows, model: model) == .worktree(first))
        #expect(SidebarRow.moving(-1, from: .worktree(second), in: rows, model: model) == .worktree(feature))
    }

    // Catches: Left on a shown detached worktree closing the whole project instead of its row
    @Test func leftClosesTheRowOfAShownDetachedWorktreeAndOtherwiseTheProject() {
        let model = model

        #expect(SidebarRow.collapsing(.worktree(second), in: rows(of: model, isOpen: true), model: model) == .detached(app.id))
        #expect(SidebarRow.collapsing(.worktree(second), in: rows(of: model), model: model) == .project(app.id))
        #expect(SidebarRow.collapsing(.worktree(feature), in: rows(of: model, isOpen: true), model: model) == .project(app.id))
        #expect(SidebarRow.collapsing(.worktree(second), in: rows(of: model, closedProject: true), model: model) == nil)
    }

    // Catches: Right opening the Detached row of a closed project, whose row is not on screen
    @Test func rightOpensTheProjectFirstThenTheRowThatHidesTheSelection() {
        let model = model

        #expect(SidebarRow.expanding(.worktree(second), in: rows(of: model, closedProject: true), model: model) == .project(app.id))
        #expect(SidebarRow.expanding(.worktree(second), in: rows(of: model), model: model) == .detached(app.id))
        #expect(SidebarRow.expanding(.worktree(second), in: rows(of: model, isOpen: true), model: model) == nil)
        #expect(SidebarRow.expanding(.worktree(feature), in: rows(of: model), model: model) == nil)
    }

    // Catches: Down onto a closed row whose first worktree is being deleted, which select refuses, so the keys stall there
    @Test func aClosedRowNeverStopsOnAWorktreeThatIsBeingDeleted() {
        let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
        let rows = [first, second].map { path in
            WorktreeRow(Worktree(path: path, head: "1111111", branch: nil, isPrunable: false), isMissing: false, isDeleting: path == first)
        }
        let model = WorkspaceModel()
        model.projects = [app, notes]
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: rows)]

        let targets = SidebarRow.stops(in: SidebarRow.rows(for: model, collapsed: [])).compactMap(\.space.worktreePath)

        #expect(!targets.contains(first))
    }

    // Catches: Right and the highlight reading another project's Detached row when two projects each have one
    @Test func eachProjectsClosedRowActsOnItsOwnSelection() {
        let other = ["/w/notes/d1", "/w/notes/d2"]
        let model = model
        model.repositories[notes.id] = RepositoryRows(
            base: Worktree(path: "/work/notes", head: "abc1234", branch: "main", isPrunable: false),
            worktrees: other.map { WorktreeRow(Worktree(path: $0, head: "2222222", branch: nil, isPrunable: false), isMissing: false) },
        )
        let rows = rows(of: model)

        #expect(SidebarRow.expanding(.worktree(other[1]), in: rows, model: model) == .detached(notes.id))
        #expect(SidebarRow.highlighted(.worktree(other[1]), in: rows, model: model) == "detached-2")
        #expect(SidebarRow.moving(-1, from: .worktree(other[1]), in: rows, model: model) == .project(notes.id))
    }

    private func deletingModel(deleting: Set<String>, isOpen: Bool = false) -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app]
        model.repositories[app.id] = RepositoryRows(
            base: Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false),
            worktrees: [first, second].map {
                WorktreeRow(Worktree(path: $0, head: "1111111", branch: nil, isPrunable: false), isMissing: false, isDeleting: deleting.contains($0))
            },
        )
        if isOpen { model.openDetached = [app.id] }
        return model
    }

    private func deletingRows(_ model: WorkspaceModel) -> [SidebarRow] {
        SidebarRow.rows(for: model, collapsed: [], openDetached: model.openDetached)
    }

    // Catches: a closed row whose worktrees are all being deleted that still stops the keys, or an open one that takes Left from the project
    @Test func aRowWhoseWorktreesAreAllBeingDeletedIsNoStopAndLeavesLeftAndRightToTheProject() {
        for isOpen in [false, true] {
            let model = deletingModel(deleting: [first, second], isOpen: isOpen)
            let rows = deletingRows(model)

            #expect(SidebarRow.stops(in: rows).map(\.space) == [.orchestrator, .scratchpad, .project(app.id)])
            #expect(SidebarRow.moving(1, from: .project(app.id), in: rows, model: model) == nil)
            #expect(SidebarRow.collapsing(.project(app.id), in: rows, model: model) == .project(app.id))
            #expect(SidebarRow.expanding(.project(app.id), in: rows, model: model) == nil)
        }
    }

    // Catches: a hidden selection behind a deleting first worktree that loses its highlight, its Right key or its Left key
    @Test func aHiddenSelectionBesideADeletingFirstWorktreeKeepsItsRowAndKeys() {
        let model = deletingModel(deleting: [first])
        let rows = deletingRows(model)

        #expect(SidebarRow.highlighted(.worktree(second), in: rows, model: model) == "detached-1")
        #expect(SidebarRow.expanding(.worktree(second), in: rows, model: model) == .detached(app.id))
        #expect(SidebarRow.moving(-1, from: .worktree(second), in: rows, model: model) == .project(app.id))
        #expect(SidebarRow.collapsing(.worktree(second), in: deletingRows(deletingModel(deleting: [first], isOpen: true)), model: model) == .detached(app.id))
    }

    // Catches: a selection that is the deleting worktree folding the Detached row or moving the keys
    @Test func aSelectionOnTheDeletingWorktreeLeavesTheDetachedRowAlone() {
        let model = deletingModel(deleting: [first])
        let rows = deletingRows(model)

        #expect(SidebarRow.highlighted(.worktree(first), in: rows, model: model) == nil)
        #expect(SidebarRow.expanding(.worktree(first), in: rows, model: model) == nil)
        #expect(SidebarRow.collapsing(.worktree(first), in: rows, model: model) != .detached(app.id))
        #expect(SidebarRow.moving(1, from: .worktree(first), in: rows, model: model) == nil)
    }

    // Catches: the stop forgetting the first worktree once its deletion ends
    @Test func theStopReturnsToTheFirstWorktreeWhenItsDeletionEnds() {
        let during = SidebarRow.stops(in: deletingRows(deletingModel(deleting: [first]))).last?.space
        let after = SidebarRow.stops(in: deletingRows(deletingModel(deleting: []))).last?.space

        #expect(during == .worktree(second))
        #expect(after == .worktree(first))
    }
}
