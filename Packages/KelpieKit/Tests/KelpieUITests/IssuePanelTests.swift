import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct IssuePanelTests {
    private let app = ProjectID(rawValue: 1)
    private let plain = ProjectID(rawValue: 2)
    private let feature = "/w/app/feature"
    private let start = ContinuousClock.now
    private let summary = IssueSummary(
        key: "ACME-1", title: "Feature", status: IssueStatus(name: "In Progress", category: .inProgress),
        typeName: "Task", typeIcon: nil, url: URL(string: "https://acme.atlassian.net/browse/ACME-1"),
    )

    private var workspace: Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.add(folder: "/work/notes")
        workspace.update([
            Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false),
            Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false),
            Worktree(path: "/w/app/detached", head: "abc1234", branch: nil, isPrunable: false),
        ], of: app)
        return workspace
    }

    /// A tracker that knows ACME-1 only for the branch that names it.
    private func panel(_ space: Space, answer: BranchIssue? = nil, details: IssueDetailsRefresh = IssueDetailsRefresh()) -> IssuePanel {
        IssuePanel.resolve(space, in: workspace, branchIssue: { branch in
            answer ?? (branch == "ACME-1/feature" ? .found(tracker: "jira", summary) : .none)
        }, details: details)
    }

    @Test func spacesWithoutABranchSayWhy() {
        #expect(panel(.scratchpad) == .absent(.scratchpad))
        #expect(panel(.worktree("/w/app/detached")) == .absent(.noBranch))
        #expect(panel(.project(plain)) == .absent(.noBranch))
        #expect(panel(.project(app)) == .absent(.noIssue))
    }

    @Test func theTrackersAnswerBecomesTheReason() {
        let settings = BranchIssue.notConfigured(message: "Add the site", settings: "jira")
        #expect(panel(.worktree(feature), answer: settings) == .absent(.notConfigured(message: "Add the site", settings: "jira")))
        #expect(panel(.worktree(feature), answer: .looking) == .absent(.looking))
        #expect(panel(.worktree(feature), answer: .unavailable("Jira could not be reached")) == .absent(.unavailable("Jira could not be reached")))
    }

    @Test func aFoundIssueShowsItsSummaryWhileItsDetailsLoad() {
        let shown = panel(.worktree(feature))
        #expect(shown == .shown(tracker: "jira", summary, details: nil, problem: nil))
        #expect(shown.snapshot(of: .worktree(feature)).isLoading)
    }

    /// Details are keyed by tracker and key, so another issue's reply never draws in this space.
    @Test func onlyTheIssuesOwnDetailsShow() {
        var refresh = IssueDetailsRefresh()
        var other = IssueDetails(summary: summary)
        other.team = "Other"
        refresh.apply(other, of: IssueReference(tracker: "github", key: "ACME-1"), at: start)
        #expect(panel(.worktree(feature), details: refresh) == .shown(tracker: "jira", summary, details: nil, problem: nil))
        let mine = IssueDetails(summary: summary)
        refresh.apply(mine, of: IssueReference(tracker: "jira", key: "ACME-1"), at: start)
        refresh.fail(IssueError("Jira could not be reached"), of: IssueReference(tracker: "jira", key: "ACME-1"), at: start + .seconds(60))
        let shown = panel(.worktree(feature), details: refresh)
        #expect(shown == .shown(tracker: "jira", summary, details: mine, problem: IssueError("Jira could not be reached")))
        let snapshot = shown.snapshot(of: .worktree(feature))
        #expect(!snapshot.isLoading && snapshot.problem == "Jira could not be reached" && snapshot.issue == mine)
    }
}

struct IssuePanelWireReasonTests {
    // Catches: state reports another reason string than the one scripts and smoke read, or an absent panel that says it is loading
    @Test func eachAbsenceReportsItsReasonAndNoIssue() {
        let reasons: [(IssueAbsence, String)] = [
            (.scratchpad, "scratchpad"), (.noBranch, "noBranch"), (.noIssue, "noIssue"),
            (.notConfigured(message: "m", settings: "jira"), "notConfigured"), (.looking, "looking"), (.unavailable("x"), "unavailable"),
        ]
        for (absence, reason) in reasons {
            let snapshot = IssuePanel.absent(absence).snapshot(of: .scratchpad)
            #expect(snapshot.absence == reason)
            #expect(snapshot.issue == nil && snapshot.key == nil && !snapshot.isLoading)
        }
    }
}
