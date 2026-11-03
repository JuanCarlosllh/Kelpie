@testable import KelpieCore
import Testing

struct DiffOpenRequestTests {
    private let home = "/Users/kelpie"
    private let app = ProjectID(rawValue: 1)
    private let feature = "/w/app/feature"

    private var workspace: Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([
            Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false),
            Worktree(path: feature, head: "abc1234", branch: "feature", isPrunable: false),
        ], of: app)
        return workspace
    }

    @Test(arguments: [
        (["path": "Sources/a.swift", "scope": "branch"], "path must be an absolute path"),
        (["scope": "branch"], "path is required"),
        (["path": "/w/app/feature/a.swift"], "scope is required"),
        (["path": "/w/app/feature/a.swift", "scope": "everything"], "scope must be uncommitted, branch or commit"),
        (["path": "/w/app/feature/a.swift", "scope": "commit"], "commit is required for scope=commit"),
        (["path": "/w/app/feature/a.swift", "scope": "commit", "commit": "--output=/tmp/x"], "commit must be a commit hash"),
        (["path": "/w/app/feature/a.swift", "scope": "branch", "commit": "abc1234"], "commit is only for scope=commit"),
        (["path": "/w/app/feature/a.swift", "scope": "branch", "preview": "maybe"], "preview must be true or false"),
        (["path": "/w/app/feature/a.swift", "scope": "branch", "line": "3"], "unknown argument line"),
    ])
    func badArgumentsFailBeforeAnyTabOpens(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try DiffOpenRequest(arguments: arguments, home: home) }
    }

    @Test func aDiffOpensAsThePreviewUnlessAskedToStay() throws {
        let preview = try DiffOpenRequest(arguments: ["path": "/w/app/feature/a.swift", "scope": "uncommitted"], home: home)
        let kept = try DiffOpenRequest(arguments: ["path": "~/a.swift", "scope": "commit", "commit": "9f8e7d6", "preview": "false"], home: home)
        #expect(preview.isPreview)
        #expect(preview.scope == .uncommitted)
        #expect(!kept.isPreview)
        #expect(kept.path == "/Users/kelpie/a.swift")
        #expect(kept.scope == .commit("9f8e7d6"))
    }

    @Test func aFileInAWorktreeDiffsAgainstThatWorktree() throws {
        let request = try DiffOpenRequest(arguments: ["path": "/w/app/feature/Sources/a.swift", "scope": "branch"], home: home)
        let destination = try request.target(in: workspace)
        let (space, target, file) = (destination.space, destination.target, destination.file)
        #expect(space == .worktree(feature))
        #expect(target == DiffTarget(root: feature, scope: .branch))
        #expect(file == "Sources/a.swift")
    }

    @Test func theRootOpensItsReviewAtTheTop() throws {
        let request = try DiffOpenRequest(arguments: ["path": feature, "scope": "uncommitted"], home: home)
        let destination = try request.target(in: workspace)
        let (space, target, file) = (destination.space, destination.target, destination.file)
        #expect(space == .worktree(feature))
        #expect(target == DiffTarget(root: feature, scope: .uncommitted))
        #expect(file == nil)
    }

    /// The section passes lowercase hashes, so an uppercase one from the socket still finds its open review.
    @Test func aCommitHashIsLowercased() throws {
        let request = try DiffOpenRequest(arguments: ["path": feature, "scope": "commit", "commit": "9F8E7D6"], home: home)
        #expect(request.scope == .commit("9f8e7d6"))
    }

    @Test func aFileInTheProjectDiffsAgainstItsCheckout() throws {
        let request = try DiffOpenRequest(arguments: ["path": "/work/app/README.md", "scope": "uncommitted"], home: home)
        let destination = try request.target(in: workspace)
        let (space, target, file) = (destination.space, destination.target, destination.file)
        #expect(space == .project(app))
        #expect(target == DiffTarget(root: "/work/app", scope: .uncommitted))
        #expect(file == "README.md")
    }

    /// `..` is resolved before the lookup, so it cannot climb out of the worktree it names.
    @Test(arguments: ["/elsewhere/a.swift", "/w/app/feature/../other/a.swift"])
    func aFileOutsideEveryRepositoryIsRefused(path: String) throws {
        let request = try DiffOpenRequest(arguments: ["path": path, "scope": "branch"], home: home)
        #expect(throws: CommandError.invalidArguments("path is not in a project")) { try request.target(in: workspace) }
    }
}
