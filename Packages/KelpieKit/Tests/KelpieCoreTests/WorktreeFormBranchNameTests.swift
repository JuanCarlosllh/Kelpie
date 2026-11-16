import KelpieCore
import Testing

struct WorktreeFormBranchNameTests {
    private func form(in segment: WorktreeForm.Segment) -> WorktreeForm {
        WorktreeForm(project: ProjectID(rawValue: 3), hasTracker: true, lastSegment: segment)
    }

    // Catches: a link kept whole as in Smart, so git refuses its colon
    @Test(arguments: [
        ("jc/fix: login?\n", "jc/fix login"),
        ("a:b~c^d?e*f[g\\h", "abcdefgh"),
        ("https://acme.atlassian.net/browse/ACME-12", "https//acme.atlassian.net/browse/ACME-12"),
    ])
    func branchNameDropsWhatGitRefusesLikeName(typed: String, kept: String) {
        var form = form(in: .smart)
        form.editBranchName(typed)

        #expect(form.branchName == kept)
    }

    @Test(arguments: [
        (WorktreeForm.Segment.name, "Fix Login", " jc/fix-login ", ["project": "3", "name": "Fix Login", "branch": "jc/fix-login"]),
        (.smart, "ACME-12", "jc/acme-12", ["project": "3", "issue": "ACME-12", "branch": "jc/acme-12"]),
        (.name, "Fix Login", " \t ", ["project": "3", "name": "Fix Login"]),
        (.name, "Fix Login", "", ["project": "3", "name": "Fix Login"]),
    ])
    func aBranchNameIsSentOnlyWhenItHasText(segment: WorktreeForm.Segment, typed: String, branch: String, sent: [String: String]) {
        var form = form(in: segment)
        for count in 1 ... typed.count {
            form.edit(String(typed.prefix(count)))
        }
        form.editBranchName(branch)

        #expect(form.arguments == sent)
    }

    @Test(arguments: [
        (WorktreeForm.Segment.name, "", "Same as the name"),
        (.name, "Fix  Login ", "Fix-Login"),
        (.name, "///", "Same as the name"),
        (.smart, "", "From the issue"),
        (.smart, "fix login", "From the issue"),
        (.smart, "ACME-12", "ACME-12/…"),
    ])
    func theBranchNamePlaceholderShowsTheBranchTheSourceGives(segment: WorktreeForm.Segment, typed: String, placeholder: String) {
        var form = form(in: segment)
        for count in 0 ... typed.count {
            form.edit(String(typed.prefix(count)))
        }

        #expect(form.branchNamePlaceholder == placeholder)
    }

    @Test func thePlaceholderFollowsTheIssueOnceItIsLookedUp() {
        let link = "https://acme.atlassian.net/browse/ACME-12"
        var form = form(in: .smart)
        form.edit(link)
        #expect(form.branchNamePlaceholder == "From the issue")

        form.resolve(link, with: .success(JiraIssueBranch(branch: "ACME-12/fix-login", summary: "Fix login", note: nil)))
        #expect(form.branchNamePlaceholder == "ACME-12/fix-login")
    }

    // Catches: the reason for a refused override staying on screen after the user changes it
    @Test func editingTheBranchNameClearsTheLastFailure() {
        var form = form(in: .name)
        form.edit("x")
        form.editBranchName("jc")
        form.startCreating()
        form.fail("a branch with this name already exists")

        form.editBranchName("jc/x")

        #expect(form.failure == nil)
    }
}
