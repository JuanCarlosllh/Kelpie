import Foundation
import KelpieCore
import Testing

struct AgentEditTests {
    private let claude = AgentKind(rawValue: "claude")
    private let now = Date(timeIntervalSince1970: 2000)

    private func report(_ change: AgentChange, detail: AgentDetail? = nil, edited: String? = nil) -> AgentReport {
        AgentReport(kind: claude, agentSession: "one", processID: 10, change: change, detail: detail, edited: edited)
    }

    private var running: AgentStatus {
        AgentStatus(kind: claude, state: .running, since: now, processID: 10, agentSession: "one", detail: AgentDetail(tool: "Edit", toolUse: "t1"))
    }

    @Test func aFinishedEditShowsInTheDetailUntilTheNextToolStarts() {
        let edited = AgentStatus.after(report(.working, edited: "/work/deploy/x"), current: running, now: now)
        #expect(edited?.detail.edited == "/work/deploy/x")
        #expect(edited?.detail.tool == "Edit")

        let next = AgentStatus.after(report(.working, detail: AgentDetail(tool: "Read", toolUse: "t2")), current: edited, now: now)
        #expect(next?.detail.edited == nil)
    }

    /// Each edit must reach the app, so an edit of the same file after another tool is a new status.
    @Test func theSameFileEditedAgainChangesTheStatusAgain() {
        let first = AgentStatus.after(report(.working, edited: "/work/deploy/x"), current: running, now: now)
        let between = AgentStatus.after(report(.working, detail: AgentDetail(tool: "Edit", toolUse: "t2")), current: first, now: now)
        let second = AgentStatus.after(report(.working, edited: "/work/deploy/x"), current: between, now: now)
        #expect(between != first)
        #expect(second != between)
    }

    @Test func aSubagentsEditKeepsTheStateAndShowsTheFile() {
        let done = AgentStatus(kind: claude, state: .done, since: now, processID: 10, agentSession: "one")
        let next = AgentStatus.after(report(.background, edited: "/work/deploy/x"), current: done, now: now)
        #expect(next?.state == .done)
        #expect(next?.detail.edited == "/work/deploy/x")
    }

    @Test func anOlderHostSendsNoEdit() throws {
        let detail = try JSONDecoder().decode(AgentDetail.self, from: Data(#"{"tool":"Edit","subagents":[]}"#.utf8))
        #expect(detail.edited == nil)
    }
}
