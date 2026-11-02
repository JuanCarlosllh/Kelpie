@testable import KelpieCore
import Testing

struct WorktreeTests {
    @Test(arguments: [
        ("ACME-24680/new-settings-toolbar", "acme-24680-new-settings-toolbar"),
        ("  Fix: Login!! ", "fix-login"),
        ("release_2.1", "release_2.1"),
        ("..hidden..", "hidden"),
        ("Café Crème", "caf-cr-me"),
        ("  Fix login  bug ", "fix-login-bug"),
    ])
    func theFolderIsALowercaseSlugThatIsSafeInAPathAndAShell(typed: String, folder: String) throws {
        #expect(try WorktreeName(typed).folder == folder)
    }

    @Test(arguments: [
        ("ACME-1/Try-It", "ACME-1/Try-It"),
        ("  Fix login  bug ", "Fix-login-bug"),
    ])
    func theBranchIsTheNameAsTypedWithWhitespaceAsDashes(typed: String, branch: String) throws {
        #expect(try WorktreeName(typed).branch == branch)
    }

    @Test(arguments: [
        ("ACME-1/\nfix\r\nlogin\r", "ACME-1/fixlogin"),
        ("a\u{2028}b\u{2029}c\u{85}d", "abcd"),
        ("tab\there\u{0}\u{7F}", "tabhere"),
        ("a~b^c:d?e*f[g\\h", "abcdefgh"),
    ])
    func theFieldDropsWhatGitRefusesInAnyBranch(typed: String, kept: String) {
        #expect(WorktreeName.typeable(typed) == kept)
    }

    @Test(arguments: ["Fix login bug", "ACME-1/try.it_2", "Café 👩‍💻 {x} @home"])
    func theFieldKeepsWhatTheNameCanUse(typed: String) {
        #expect(WorktreeName.typeable(typed) == typed)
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
            Worktree(path: "/work/locked", head: "ccc", branch: "ACME-1/x", isPrunable: false, isLocked: true),
            Worktree(path: "/work/gone", head: "ddd", branch: nil, isPrunable: true),
        ])
    }

    @Test func emptyOutputHasNoWorktrees() {
        #expect(WorktreeList.parse("").isEmpty)
    }

    @Test func aCreateRequestNamesTheWorktreeAndOptionallyTheProject() throws {
        #expect(try WorktreeRequest(arguments: ["name": "ACME-1/x"]) == WorktreeRequest(project: nil, name: WorktreeName("ACME-1/x")))
        #expect(try WorktreeRequest(arguments: ["name": "x", "project": "2"]).project == ProjectID(rawValue: 2))
    }

    @Test(arguments: [
        ([:], "name is required"),
        (["name": "x", "branch": "main"], "unknown argument branch"),
        (["name": "x", "project": "two"], "project must be a project ID from kelpie state"),
        (["name": "///"], "the name needs a letter or a digit"),
    ])
    func badCreateRequestsAreRejected(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try WorktreeRequest(arguments: arguments) }
    }
}
