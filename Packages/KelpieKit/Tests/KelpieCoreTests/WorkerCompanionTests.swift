import Foundation
import KelpieCore
import Testing

struct WorkerCompanionTests {
    private func pullRequest(_ number: Int, _ state: String, project: String? = nil) -> WorkerPullRequest {
        WorkerPullRequest(number: number, url: "https://example.com/\(number)", state: state, checks: nil, project: project)
    }

    private func worker(_ pullRequests: [WorkerPullRequest], companions: [WorkerCompanion] = []) -> WorkerSnapshot {
        WorkerSnapshot(
            terminal: TerminalID(rawValue: 7), project: "app", worktree: "/trees/app/a", branch: "ACME-7/fix", agent: .done,
            pullRequests: pullRequests, companions: companions,
        )
    }

    /// Two repositories may each have a pull request 12, so a merge in one never hides a merge in the other.
    @Test func aCompanionsPullRequestMergesApartFromTheWorkersOwnWithTheSameNumber() {
        let before = worker([pullRequest(12, "merged"), pullRequest(12, "open", project: "deploy")])
        let after = worker([pullRequest(12, "merged"), pullRequest(12, "merged", project: "deploy")])
        let events = WorkerEvent.merges(from: [before], to: [after])
        #expect(events == [WorkerEvent(.merged, terminal: TerminalID(rawValue: 7), details: ["number": "12", "project": "deploy"])])
        #expect(events.first?.line == "merged terminal=7 number=12 project=deploy")
    }

    @Test func aCompanionsPullRequestOpensFromTheCompanionsSpace() {
        let companion = WorkerCompanion(project: "deploy", folder: "/trees/deploy/x", branch: "ACME-7/deploy", pullRequest: nil)
        let snapshot = worker([], companions: [companion])
        #expect(snapshot.space(of: pullRequest(3, "open", project: "deploy")) == .worktree("/trees/deploy/x"))
        #expect(snapshot.space(of: pullRequest(3, "open")) == .worktree("/trees/app/a"))
    }

    @Test func aWorkerWithoutCompanionsReportsNone() {
        #expect(worker([]).companions == nil)
    }

    @Test func theActivityNamesTheCompanionsProject() {
        let time = Date(timeIntervalSince1970: 1000)
        let event = WorkerEvent(.companion, terminal: TerminalID(rawValue: 7), details: ["project": "deploy", "branch": "ACME-7/deploy", "folder": "/x"])
        #expect(ActivityEntry.event(event, lastMessage: nil, at: time) == ActivityEntry(
            actor: .kelpie,
            line: "Edited files in deploy",
            detail: "ACME-7/deploy",
            at: time,
        ))
        #expect(ActivityEntry.pullRequestOpened(4, of: "deploy", at: time).line == "Pull request #4 of deploy opened")
    }
}
