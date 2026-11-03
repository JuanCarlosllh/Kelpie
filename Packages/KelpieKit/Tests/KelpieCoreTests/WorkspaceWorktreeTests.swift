@testable import KelpieCore
import Testing

struct WorkspaceWorktreeTests {
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let app = ProjectID(rawValue: 1)
    private let docs = ProjectID(rawValue: 2)
    private let feature = "/w/app/feature"

    private func worktree(_ path: String, branch: String? = nil, prunable: Bool = false) -> Worktree {
        Worktree(path: path, head: "abc1234", branch: branch, isPrunable: prunable)
    }

    private var main: Worktree {
        worktree("/work/app", branch: "main")
    }

    private func repository() -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([main, worktree(feature)], of: app)
        return workspace
    }

    /// Two projects of one repository list the same linked worktree.
    private func monorepo() -> Workspace {
        var workspace = repository()
        workspace.add(folder: "/work/app/docs")
        workspace.update([main, worktree(feature)], of: docs)
        return workspace
    }

    private func relaunched(selecting path: String) -> Workspace {
        let projects = [
            Project(id: app, name: "app", folder: "/work/app"),
            Project(id: ProjectID(rawValue: 2), name: "other", folder: "/work/other"),
        ]
        return Workspace(saved: SavedWorkspace(lastProjectID: 2, projects: projects, selectedProject: app, selectedWorktree: path))
    }

    @Test func theBaseIsTheWorktreeThatHoldsTheProjectFolderAndTheOthersAreRows() {
        let workspace = repository()

        #expect(workspace.base(of: app) == main)
        #expect(workspace.worktrees(of: app).map(\.path) == [feature])
    }

    @Test func aSpaceShowsTheBaseOfItsProjectOrItsWorktree() {
        let workspace = repository()

        #expect(workspace.worktree(of: .project(app)) == main)
        #expect(workspace.worktree(of: .worktree(feature)) == worktree(feature))
        #expect(workspace.worktree(of: .worktree("/w/app/gone")) == nil)
        #expect(workspace.worktree(of: .scratchpad) == nil)
    }

    @Test func aProjectInASubfolderUsesTheWorktreeAroundItAsItsBase() {
        var workspace = Workspace()
        workspace.add(folder: "/work/mono/app")
        workspace.update([worktree("/work/mono", branch: "main"), worktree("/work/mono-x")], of: app)

        #expect(workspace.base(of: app)?.path == "/work/mono")
        #expect(workspace.worktrees(of: app).map(\.path) == ["/work/mono-x"])
    }

    @Test func aProjectThatIsALinkedWorktreeListsTheMainWorktreeAsARow() {
        var workspace = Workspace()
        workspace.add(folder: feature)
        workspace.update([main, worktree(feature)], of: app)

        #expect(workspace.base(of: app)?.path == feature)
        #expect(workspace.worktrees(of: app) == [main])
    }

    @Test func aFolderOutsideGitHasNoBaseAndNoRows() {
        var workspace = repository()

        workspace.update(nil, of: app)

        #expect(workspace.base(of: app) == nil)
        #expect(workspace.worktrees(of: app).isEmpty)
    }

    @Test func aWorktreeIsASpaceThatStartsInItsFolderAndBelongsToItsProject() {
        let workspace = repository()

        #expect(workspace.contains(.worktree(feature)))
        #expect(!workspace.contains(.worktree("/w/other")))
        #expect(!workspace.contains(.worktree("/work/app")))
        #expect(workspace.startFolder(of: .worktree(feature), home: "/Users/me") == feature)
        #expect(workspace.project(of: .worktree(feature)) == app)
        #expect(workspace.project(of: .project(app)) == app)
        #expect(workspace.project(of: .scratchpad) == nil)
    }

    @Test func aPrunableWorktreeShowsOnlyWhileItHoldsTerminals() {
        var workspace = repository()
        workspace.attach(one, to: .worktree(feature))

        workspace.update([main, worktree(feature, prunable: true)], of: app)
        #expect(workspace.contains(.worktree(feature)))

        workspace.detach(one)
        #expect(workspace.worktrees(of: app).isEmpty)
        #expect(!workspace.contains(.worktree(feature)))
    }

    @Test func aWorktreeRemovedOutsideKelpieKeepsItsRowWhileItsTerminalsRun() {
        var workspace = repository()
        workspace.attach(one, to: .worktree(feature))

        workspace.update([main], of: app)
        #expect(workspace.worktrees(of: app).map(\.path) == [feature])

        workspace.detach(one)
        workspace.update([main], of: app)
        #expect(workspace.worktrees(of: app).isEmpty)
    }

    @Test func selectingAWorktreeSelectsItsProjectAndSelectingTheProjectLeavesIt() throws {
        var workspace = repository()

        try workspace.select(.worktree(feature))
        #expect(workspace.selected == .worktree(feature))
        #expect(workspace.saved.selectedProject == app)

        try workspace.select(.project(app))
        #expect(workspace.selected == .project(app))
        #expect(workspace.saved.selectedWorktree == nil)
        #expect(throws: CommandError.invalidArguments("no worktree with this path")) { try workspace.select(.worktree("/w/other")) }
    }

    @Test func aSharedWorktreeStaysWithTheOldestProjectWhenTheOrderChanges() throws {
        var workspace = monorepo()

        try workspace.move(docs, to: 0)

        #expect(workspace.project(of: .worktree(feature)) == app)
        #expect(workspace.worktrees(of: app).map(\.path) == [feature])
    }

    /// Moving the owner below the other project keeps the shared worktree, and its selection, with the owner.
    @Test func aMoveKeepsASelectedWorktreeOfTheMovedProjectAndOtherwiseSelectsTheMovedProject() throws {
        var workspace = monorepo()
        try workspace.select(.worktree(feature))

        try workspace.move(app, to: 1)
        #expect(workspace.selected == .worktree(feature))

        try workspace.move(docs, to: 1)
        #expect(workspace.selected == .project(docs))
    }

    @Test func selectingAWorktreeTerminalSelectsTheWorktree() throws {
        var workspace = repository()
        workspace.attach(one, to: .worktree(feature))

        try workspace.selectTerminal(one)

        #expect(workspace.selected == .worktree(feature))
        #expect(workspace.focusedTerminal == one)
    }

    @Test func aSavedWorktreeSelectionWaitsUntilGitListsIt() {
        var workspace = relaunched(selecting: feature)
        #expect(workspace.selected == .project(app))

        workspace.update([main, worktree(feature)], of: app)

        #expect(workspace.selected == .worktree(feature))
    }

    @Test func aSavedWorktreeThatGitNoLongerListsFallsBackToItsProject() {
        var workspace = relaunched(selecting: feature)

        workspace.update([worktree("/work/other", branch: "main")], of: ProjectID(rawValue: 2))
        #expect(workspace.saved.selectedWorktree == feature)

        workspace.update([main], of: app)
        #expect(workspace.selected == .project(app))
        #expect(workspace.saved.selectedWorktree == nil)
    }

    @Test func removingAProjectHandsBackTheTerminalsOfItsWorktrees() throws {
        var workspace = repository()
        workspace.attach(one, to: .project(app))
        workspace.attach(two, to: .worktree(feature))
        try workspace.select(.worktree(feature))

        #expect(try workspace.remove(app) == [one, two])
        #expect(workspace.selected == .scratchpad)
        #expect(workspace.saved.selectedWorktree == nil)
        #expect(!workspace.contains(.worktree(feature)))
    }

    @Test func onlyAWorktreeRowCanBeDeleted() throws {
        let workspace = repository()

        #expect(try workspace.deletionTarget(of: feature).id == app)
        for path in ["/work/app", "/w/other"] {
            #expect(throws: CommandError.invalidArguments("no worktree with this path")) { try workspace.deletionTarget(of: path) }
        }
    }

    @Test(arguments: ["/w/app/feature", "/w/app/feature/packages/web"])
    func aWorktreeThatHoldsTheFolderOfAProjectIsKept(folder: String) {
        var workspace = repository()
        workspace.add(folder: folder)

        #expect(throws: CommandError.invalidArguments("this worktree holds the folder of a project")) { try workspace.deletionTarget(of: feature) }
    }

    @Test func aWorktreeGitDroppedCanBeDeletedWhileItsTerminalsRun() throws {
        var workspace = repository()
        workspace.attach(one, to: .worktree(feature))

        workspace.update([main], of: app)

        #expect(try workspace.deletionTarget(of: feature).id == app)
    }

    @Test func aDeletedSelectedWorktreeLeavesItsProjectSelected() throws {
        var workspace = repository()
        workspace.attach(one, to: .worktree(feature))
        try workspace.select(.worktree(feature))

        workspace.detach(one)
        workspace.update([main], of: app)

        #expect(workspace.selected == .project(app))
    }

    @Test func deletingTheSelectedWorktreeSelectsItsProjectAtOnce() throws {
        var workspace = repository()
        try workspace.select(.worktree(feature))

        #expect(try workspace.beginDeletion(of: feature).id == app)
        #expect(workspace.selected == .project(app))
        #expect(workspace.isDeleting(.worktree(feature)))
        #expect(!workspace.isDeleting(.project(app)))
        #expect(!workspace.isDeleting(.scratchpad))
    }

    @Test func deletingAnotherWorktreeKeepsTheSelectionAndSavesNothing() throws {
        var workspace = repository()
        workspace.update([main, worktree(feature), worktree("/w/app/other")], of: app)
        try workspace.select(.worktree("/w/app/other"))
        let saved = workspace.saved

        _ = try workspace.beginDeletion(of: feature)

        #expect(workspace.selected == .worktree("/w/app/other"))
        #expect(workspace.saved == saved)
    }

    @Test func aWorktreeIsDeletedOnceAndOnlyARowCanBe() throws {
        var workspace = repository()
        _ = try workspace.beginDeletion(of: feature)

        #expect(throws: CommandError.invalidArguments("this worktree is already being deleted")) { try workspace.beginDeletion(of: feature) }
        for path in ["/work/app", "/w/other"] {
            #expect(throws: CommandError.invalidArguments("no worktree with this path")) { try workspace.beginDeletion(of: path) }
        }
    }

    @Test func aDeletingWorktreeAndItsTerminalsCannotBeSelectedUntilTheDeletionEnds() throws {
        var workspace = repository()
        workspace.attach(one, to: .worktree(feature))
        _ = try workspace.beginDeletion(of: feature)

        #expect(throws: CommandError.invalidArguments("this worktree is being deleted")) { try workspace.select(.worktree(feature)) }
        #expect(throws: TerminalError.worktreeDeleting) { try workspace.selectTerminal(one) }
        #expect(workspace.selected == .project(app))

        workspace.endDeletion(of: feature)

        try workspace.selectTerminal(one)
        #expect(workspace.selected == .worktree(feature))
    }

    @Test func aNewWorktreeGoesToTheNamedProjectOrTheSelectedOne() throws {
        var workspace = repository()

        try workspace.select(.worktree(feature))
        #expect(try workspace.targetProject(nil).id == app)
        #expect(try workspace.targetProject(app).id == app)
        #expect(throws: CommandError.invalidArguments("no project 9")) { try workspace.targetProject(ProjectID(rawValue: 9)) }

        try workspace.select(.scratchpad)
        #expect(throws: CommandError.invalidArguments("the Scratchpad is selected, so pass project=N")) { try workspace.targetProject(nil) }
    }
}
