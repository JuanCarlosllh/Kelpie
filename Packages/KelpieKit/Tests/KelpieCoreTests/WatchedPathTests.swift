import KelpieCore
import Testing

struct WatchedPathTests {
    private let linked = (root: "/w/app/feature", gitDir: "/w/app/.git/worktrees/feature")
    private let main = (root: "/w/app", gitDir: "/w/app/.git")

    @Test(arguments: [
        ("/w/app/feature/Sources/a.swift", WatchedPath.Kind.files),
        ("/w/app/feature", .files),
        ("/w/app/.git/worktrees/feature/logs/HEAD", .git),
        ("/w/app/.git/worktrees/feature/HEAD", .git),
        ("/w/app/.git/worktrees/feature/index", .git),
        ("/w/app/.git/worktrees/feature/index.lock", .ignored),
        ("/w/app/.git/worktrees/feature/rebase-merge/done", .git),
        ("/w/app/other/a.swift", .ignored),
        ("/w/app/feature-two/a.swift", .ignored),
    ])
    func aLinkedWorktreeSortsItsEvents(path: String, kind: WatchedPath.Kind) {
        #expect(WatchedPath.kind(of: path, root: linked.root, gitDir: linked.gitDir) == kind)
    }

    /// In a main checkout the git folder sits inside the watched folder, and its object writes would flood every commit.
    @Test(arguments: [
        ("/w/app/a.swift", WatchedPath.Kind.files),
        ("/w/app/.git/logs/HEAD", .git),
        ("/w/app/.git/objects/9d/367f44016df9fa0cc1fd595f1725d7d2cccca5", .ignored),
        ("/w/app/.git/refs/heads/main.lock", .ignored),
    ])
    func aMainCheckoutKeepsItsObjectsOut(path: String, kind: WatchedPath.Kind) {
        #expect(WatchedPath.kind(of: path, root: main.root, gitDir: main.gitDir) == kind)
    }
}
