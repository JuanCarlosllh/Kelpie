@testable import KelpieCore
import Testing

struct WorktreeTests {
    @Test(arguments: [
        ("ACME-24680/new-settings-toolbar", "acme-24680-new-settings-toolbar"),
        ("  Fix: Login!! ", "fix-login"),
        ("release_2.1", "release_2.1"),
        ("..hidden..", "hidden"),
        ("Café Crème", "caf-cr-me"),
    ])
    func theFolderIsALowercaseSlugThatIsSafeInAPathAndAShell(typed: String, folder: String) throws {
        #expect(try WorktreeName(typed).folder == folder)
    }

    @Test(arguments: ["", "   ", "///", ".", "..", "_", "-.-"])
    func aNameWithoutALetterOrADigitGivesNoFolder(typed: String) {
        #expect(throws: CommandError.invalidArguments("the name needs a letter or a digit")) { try WorktreeName(typed) }
    }

    @Test func aFolderNameMustFitTheFileSystem() throws {
        #expect(try WorktreeName(String(repeating: "a", count: 255)).folder.count == 255)
        #expect(throws: CommandError.invalidArguments("the name is too long")) { try WorktreeName(String(repeating: "a", count: 256)) }
    }

    @Test func theListKeepsEveryWorktreeThatCanHoldATerminal() {
        let output = [
            "worktree /work/kelpie", "HEAD aaa", "branch refs/heads/main", "",
            "worktree /work/with space", "HEAD bbb", "detached", "",
            "worktree /work/locked", "HEAD ccc", "branch refs/heads/ACME-1/x", "locked moved to a disk", "",
            "worktree /work/gone", "HEAD ddd", "detached", "prunable gitdir file points to non-existent location", "",
            "worktree /work/bare.git", "bare", "",
        ].joined(separator: "\0") + "\0"

        #expect(WorktreeList.parse(output) == [
            Worktree(path: "/work/kelpie", head: "aaa", branch: "main", isPrunable: false),
            Worktree(path: "/work/with space", head: "bbb", branch: nil, isPrunable: false),
            Worktree(path: "/work/locked", head: "ccc", branch: "ACME-1/x", isPrunable: false),
            Worktree(path: "/work/gone", head: "ddd", branch: nil, isPrunable: true),
        ])
    }

    @Test func emptyOutputHasNoWorktrees() {
        #expect(WorktreeList.parse("").isEmpty)
    }
}
