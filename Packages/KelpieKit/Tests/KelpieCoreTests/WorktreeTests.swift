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

    // Catches: an issue argument rejected as unknown, or its text passed on untrimmed
    @Test func aCreateRequestCanNameAJiraIssueInstead() throws {
        #expect(try WorktreeRequest(arguments: ["issue": " https://acme.atlassian.net/browse/ACME-1 ", "project": "2"])
            == WorktreeRequest(project: ProjectID(rawValue: 2), source: .issue("https://acme.atlassian.net/browse/ACME-1")))
    }

    // Catches: a base dropped on the way to git, so the branch silently starts at the default
    @Test func aCreateRequestCanStartFromABase() throws {
        #expect(try WorktreeRequest(arguments: ["name": "x", "base": " origin/release-1 "])
            == WorktreeRequest(project: nil, source: .name(WorktreeName("x")), base: "origin/release-1"))
        #expect(try WorktreeRequest(arguments: ["name": "x"]).base == nil)
    }

    // Catches: the override renaming the folder too, or its whitespace reaching git
    @Test func aBranchArgumentOverridesTheBranchWhileTheFolderFollowsTheName() throws {
        let request = try WorktreeRequest(arguments: ["name": "Fix Login", "branch": " jc/fix  login "])

        #expect(try request.source == .name(WorktreeName("Fix Login")))
        #expect(request.branch == "jc/fix-login")
    }

    @Test func aBranchArgumentOverridesTheBranchOfAnIssue() throws {
        let request = try WorktreeRequest(arguments: ["issue": "ACME-1", "branch": "jc/acme-1"])

        #expect(request.source == .issue("ACME-1"))
        #expect(request.branch == "jc/acme-1")
    }

    @Test func withoutABranchArgumentTheSourceGivesTheBranch() throws {
        #expect(try WorktreeRequest(arguments: ["name": "x"]).branch == nil)
    }

    // Catches: a key branch and a KEY/slug branch both reaching git, which fails late with a vague error
    @Test(arguments: [
        ("ACME-12/fix-login", ["main", "ACME-12"], "ACME-12"),
        ("ACME-12", ["ACME-12/fix-login"], "ACME-12/fix-login"),
        ("a/b/c", ["a"], "a"),
    ])
    func aBranchCannotSitUnderOrAboveAnotherBranch(new: String, existing: [String], blocking: String) {
        #expect(WorktreeError.conflict(creating: new, among: existing) == .branchConflict(existing: blocking, new: new))
        #expect(WorktreeError.branchConflict(existing: blocking, new: new).description
            == "the branch \(blocking) already exists, so git cannot create \(new)")
    }

    // Catches: a shared text prefix taken for a path prefix, or the branch itself counted as its own conflict
    @Test(arguments: [("ACME-1/x", ["ACME-12", "ACME-1/xy", "ACME-1/x"]), ("ACME-12", ["ACME-1", "ACME-123/a"])])
    func branchesThatOnlyShareTextDoNotConflict(new: String, existing: [String]) {
        #expect(WorktreeError.conflict(creating: new, among: existing) == nil)
    }

    // Catches: the same name in another case, or a text prefix in another case, reported as a path conflict
    @Test(arguments: [("acme-12", ["ACME-12"]), ("ACME-1/x", ["acme-12"]), ("ACME-12", ["acme-1", "Acme-123/a"])])
    func caseFoldingDoesNotTurnTextOrNameMatchesIntoPathConflicts(new: String, existing: [String]) {
        #expect(WorktreeError.conflict(creating: new, among: existing) == nil)
    }

    // Catches: the message naming the new branch's spelling instead of the existing branch as git has it
    @Test(arguments: [
        ("acme-12", ["main", "Acme-12/Fix"], "Acme-12/Fix"),
        ("ACME-12/Fix/deep", ["main", "acme-12/fix"], "acme-12/fix"),
    ])
    func aConflictOfAnotherCaseNamesTheExistingBranchAsGitHasIt(new: String, existing: [String], blocking: String) {
        #expect(WorktreeError.conflict(creating: new, among: existing) == .branchConflict(existing: blocking, new: new))
    }

    // Catches: an existing branch taken for a new name, so git creates a branch instead of opening it
    @Test func aCreateRequestCanOpenAnExistingBranch() throws {
        #expect(try WorktreeRequest(arguments: ["existing": " origin/jc/Fix-Login ", "project": "2"])
            == WorktreeRequest(project: ProjectID(rawValue: 2), source: .existing("origin/jc/Fix-Login")))
    }

    // Catches: a folder named after origin/, or a folder rule other than the one Name uses
    @Test(arguments: [("origin/jc/Fix-Login", "jc-fix-login", "jc/Fix-Login"), ("ACME-1/x", "acme-1-x", "ACME-1/x")])
    func anExistingBranchNamesTheFolderLikeNameDoes(existing: String, folder: String, branch: String) throws {
        let name = try WorktreeName(existing: existing)

        #expect(name.folder == folder)
        #expect(name.branch == branch)
    }

    @Test(arguments: [
        ([:], "name, issue or existing is required"),
        (["name": "x", "issue": "ACME-1"], "give only one of name, issue and existing"),
        (["name": "x", "existing": "main"], "give only one of name, issue and existing"),
        (["issue": "ACME-1", "existing": "main"], "give only one of name, issue and existing"),
        (["existing": " "], "the existing branch is empty"),
        (["existing": "main", "base": "origin/main"], "base does not apply to an existing branch, which keeps its commits"),
        (["existing": "main", "branch": "x"], "branch does not apply to an existing branch, which keeps its name"),
        (["issue": "  "], "the issue is empty"),
        (["name": "x", "base": " "], "the base is empty"),
        (["name": "x", "branch": " \n "], "the branch is empty"),
        (["name": "x", "project": "two"], "project must be a project ID from kelpie state"),
        (["name": "///"], "the name needs a letter or a digit"),
    ])
    func badCreateRequestsAreRejected(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try WorktreeRequest(arguments: arguments) }
    }
}
