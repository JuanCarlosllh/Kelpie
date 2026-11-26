import Foundation
import KelpieCore
import Testing

struct CompanionTests {
    private let head = "c8c2bc3ecbeef4417a58cf7bbce4d3d2fb37d6a2"
    private let start = Date(timeIntervalSince1970: 1000)
    private let home = Space.worktree("/trees/app/a")
    private let deployWorktree = "/trees/deploy/x"

    private func tree(_ path: String, branch: String? = nil) -> Worktree {
        Worktree(path: path, head: head, branch: branch, isPrunable: false)
    }

    /// An app and a deploy repository, each with worktrees, and one worktree that `claude -w` made inside the deploy repository.
    private func workspace() -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.add(folder: "/work/deploy")
        workspace.update([tree("/work/app", branch: "main"), tree("/trees/app/a", branch: "ACME-7/fix"), tree("/trees/app/b")], of: app)
        workspace.update(
            [tree("/work/deploy", branch: "main"), tree(deployWorktree, branch: "ACME-7/deploy"), tree("/work/deploy/.claude/worktrees/w")],
            of: deploy,
        )
        return workspace
    }

    private var app: ProjectID {
        ProjectID(rawValue: 1)
    }

    private var deploy: ProjectID {
        ProjectID(rawValue: 2)
    }

    @Test func theInnermostSpaceHoldsAFile() {
        let workspace = workspace()
        #expect(workspace.space(holding: "/trees/deploy/x/values.yaml") == .worktree(deployWorktree))
        #expect(workspace.space(holding: "/work/deploy/.claude/worktrees/w/a.txt") == .worktree("/work/deploy/.claude/worktrees/w"))
        #expect(workspace.space(holding: "/work/deploy/src/a.txt") == .project(deploy))
        #expect(workspace.space(holding: "/work/deployment/a.txt") == nil)
        #expect(workspace.space(holding: "/elsewhere/a.txt") == nil)
    }

    @Test func anEditLinksAnotherSpaceOrAFolderOutsideAndNeverItsHome() {
        let workspace = workspace()
        #expect(workspace.companionTarget(ofEditAt: "/trees/app/a/src/x.swift", from: home) == nil)
        #expect(workspace.companionTarget(ofEditAt: "/trees/deploy/x/values.yaml", from: home) == .space(.worktree(deployWorktree)))
        #expect(workspace.companionTarget(ofEditAt: "/work/app/src/x.swift", from: home) == .space(.project(app)))
        #expect(workspace.companionTarget(ofEditAt: "/elsewhere/a.txt", from: home) == .outside)
    }

    @Test func theScratchpadAndTheOrchestratorHaveNoCompanions() {
        let workspace = workspace()
        #expect(workspace.companionTarget(ofEditAt: "/trees/deploy/x/values.yaml", from: .scratchpad) == nil)
        #expect(workspace.companionTarget(ofEditAt: "/trees/deploy/x/values.yaml", from: .orchestrator) == nil)
    }

    /// Each saved change rewrites the projects file, so the time of the last edit moves once a minute at most.
    @Test func aLinkIsMadeOnceAndItsTimeMovesByTheMinute() {
        var workspace = workspace()
        let first = workspace.link(deployWorktree, to: home, at: start)
        let soon = workspace.link(deployWorktree, to: home, at: start + 30)
        #expect(first && !soon)
        #expect(workspace.companionLinks == [CompanionLink(home: "/trees/app/a", folder: deployWorktree, edited: start)])
        let later = workspace.link(deployWorktree, to: home, at: start + 61)
        #expect(!later)
        #expect(workspace.companionLinks.first?.edited == start + 61)
    }

    @Test func eachEndKnowsTheOther() {
        var workspace = workspace()
        workspace.link(deployWorktree, to: home, at: start)
        workspace.link(deployWorktree, to: .worktree("/trees/app/b"), at: start)
        #expect(workspace.companions(of: home).map(\.folder) == [deployWorktree])
        #expect(workspace.homes(of: .worktree(deployWorktree)) == [home, .worktree("/trees/app/b")])
        #expect(workspace.space(atFolder: deployWorktree) == .worktree(deployWorktree))
        #expect(workspace.space(atFolder: "/work/deploy") == .project(deploy))
        #expect(workspace.space(atFolder: "/elsewhere") == nil)
    }

    @Test func unlinkingFromOneHomeKeepsTheOthersAndWithoutAHomeDropsThemAll() throws {
        var workspace = workspace()
        workspace.link(deployWorktree, to: home, at: start)
        workspace.link(deployWorktree, to: .worktree("/trees/app/b"), at: start)
        try workspace.unlink(deployWorktree, from: home)
        #expect(workspace.homes(of: .worktree(deployWorktree)) == [.worktree("/trees/app/b")])
        try workspace.unlink(deployWorktree, from: nil)
        #expect(workspace.saved.companions == nil)
        var again = workspace
        #expect(throws: CommandError.self) { try again.unlink(deployWorktree, from: nil) }
    }

    @Test func removingAProjectEndsTheLinksAtEitherEnd() throws {
        var workspace = workspace()
        workspace.link(deployWorktree, to: home, at: start)
        workspace.link("/trees/app/b", to: .worktree(deployWorktree), at: start)
        workspace.link("/elsewhere", to: .worktree("/trees/app/b"), at: start)
        _ = try workspace.remove(deploy)
        #expect(workspace.companionLinks.map(\.folder) == ["/elsewhere"])
    }

    @Test func aFolderThatWentAwayEndsItsLinks() {
        var workspace = workspace()
        workspace.link(deployWorktree, to: home, at: start)
        workspace.link("/elsewhere", to: home, at: start)
        workspace.pruneCompanions { $0 != "/elsewhere" }
        #expect(workspace.companionLinks.map(\.folder) == [deployWorktree])
        workspace.forgetCompanions(at: [deployWorktree])
        #expect(workspace.saved.companions == nil)
    }

    /// Only a quiet worktree that no other space works from may go with its home.
    @Test func onlyQuietUnsharedWorktreesAreRemovable() {
        var workspace = workspace()
        for folder in [deployWorktree, "/work/deploy", "/elsewhere", "/work/deploy/.claude/worktrees/w", "/trees/app/b"] {
            workspace.link(folder, to: home, at: start)
        }
        workspace.attach(workspace.newTerminal().id, to: .worktree("/work/deploy/.claude/worktrees/w"))
        workspace.link("/trees/app/b", to: .project(app), at: start)
        #expect(workspace.removableCompanions(of: [home]) == [deployWorktree])
        #expect(workspace.removableCompanions(of: [home], sparing: [deployWorktree]) == [])
    }

    @Test func stateNamesTheHomeAndTheCompanionBySpace() {
        var workspace = workspace()
        workspace.link(deployWorktree, to: home, at: start)
        workspace.link("/elsewhere", to: .project(app), at: start)
        let edited = start.formatted(.iso8601)
        #expect(workspace.companionSnapshots() == [
            CompanionSnapshot(space: "/trees/app/a", folder: deployWorktree, companion: deployWorktree, edited: edited),
            CompanionSnapshot(space: "1", folder: "/elsewhere", companion: nil, edited: edited),
        ])
    }

    @Test func anOlderProjectsFileHasNoCompanionsAndANewOneWithoutLinksWritesNone() throws {
        let older = try JSONDecoder().decode(SavedWorkspace.self, from: Data(#"{"lastProjectID":0,"projects":[]}"#.utf8))
        #expect(older.companions == nil)
        let written = try String(bytes: JSONEncoder().encode(SavedWorkspace()), encoding: .utf8)
        #expect(written?.contains("companions") == false)
    }

    @Test func unlinkTakesAnAbsoluteFolderAndAnOptionalHome() throws {
        let request = try CompanionUnlinkRequest(arguments: ["folder": "/trees/deploy/x", "space": "1"])
        #expect(request.home == .project(ProjectID(rawValue: 1)))
        #expect(try CompanionUnlinkRequest(arguments: ["folder": "/trees/deploy/x"]).home == nil)
        #expect(throws: CommandError.self) { try CompanionUnlinkRequest(arguments: ["folder": "deploy"]) }
        #expect(throws: CommandError.self) { try CompanionUnlinkRequest(arguments: ["folder": "/x", "other": "1"]) }
    }
}
