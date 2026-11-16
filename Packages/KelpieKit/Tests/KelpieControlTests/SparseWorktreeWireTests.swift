import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct SparseWorktreeWireTests {
    // Catches: a full checkout reported with an empty list, which a script reads as a worktree with no folders
    @Test func stateReportsTheSparseFoldersOfASparseWorktreeOnly() throws {
        let app = ProjectID(rawValue: 1)
        let worktrees = [
            WorktreeSnapshot(
                project: app,
                worktree: Worktree(path: "/work/app", head: "abc", branch: "main", isPrunable: false),
                isBase: true,
                isMissing: false,
            ),
            WorktreeSnapshot(
                project: app,
                worktree: Worktree(path: "/w/app/x", head: "def", branch: "x", isPrunable: false, sparseFolders: ["docs", "src/my app"]),
                isBase: false,
                isMissing: false,
            ),
        ]

        let line = try String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [], worktrees: worktrees)), encoding: .utf8)

        #expect(line == #"{"documents":[],"layouts":[],"projects":[],"terminals":[],"version":"1","windows":[],"worktrees":["#
            + #"{"branch":"main","head":"abc","isBase":true,"isDeleting":false,"isMissing":false,"name":"app","path":"/work/app","project":1},"#
            + #"{"branch":"x","head":"def","isBase":false,"isDeleting":false,"isMissing":false,"name":"x","path":"/w/app/x","project":1,"#
            + #""sparseFolders":["docs","src/my app"]}]}"# + "\n")
    }
}
