import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

/// The program turns on bracketed paste and prints each line it reads, so a line shows only once its Return arrived.
struct AgentSteerHostTests {
    private static let reader = #"printf '\033[?2004h'; stty -echo; sleep 300 & echo "agent=$!=end"; "#
        + #"while IFS= read -r line; do echo "got[$line]"; done"#

    private func steer(_ action: AgentSteer.Action, for status: AgentStatus, ago: TimeInterval = 0) -> SessionFrame {
        .steer(AgentSteer(agentSession: status.agentSession, since: status.since.addingTimeInterval(-ago), action: action))
    }

    @Test func textForAnIdleAgentIsPastedThenSubmittedAndTheAgentRuns() throws {
        let host = try HostFixture.start(command: Self.reader)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.done, process: process)
        let done = try #require(try host.currentAgent())
        let app = try host.control()
        defer { app.close() }

        app.send(steer(.send("fix it\r\nplease \u{1B}[201~now\u{07}"), for: done))
        let text = relay.output(until: "now\u{1B}[201~]")

        #expect(text.contains("got[\u{1B}[200~fix it]"))
        #expect(text.contains("got[please [201~now\u{1B}[201~]"))
        #expect(try host.currentAgent()?.state == .running)
    }

    /// Text typed into a turn the app did not see would land in a prompt, so a stale or busy send types nothing.
    @Test func textForAnotherStateOrFromAReporterIsDropped() throws {
        let host = try HostFixture.start(command: Self.reader)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.idle, process: process)
        let idle = try #require(try host.currentAgent())
        let app = try host.control()
        defer { app.close() }
        let reporter = try host.client()
        defer { reporter.close() }
        reporter.hello(role: .reporter)

        reporter.send(steer(.send("sneaky"), for: idle))
        app.send(steer(.send("stale"), for: idle, ago: 5))
        app.send(steer(.send("fresh"), for: idle))
        let text = relay.output(until: "fresh")
        app.send(steer(.send("again"), for: idle))
        usleep(400_000)
        relay.send(.input(Array("typed\r".utf8)))
        let later = relay.output(until: "got[typed]")

        #expect(!text.contains("sneaky"))
        #expect(!text.contains("stale"))
        #expect(!later.contains("again"))
    }

    @Test func anInterruptSendsEscapeInTheAgentsKeyboardModeAndLeavesItIdle() throws {
        let host = try HostFixture.start(command: #"printf '\033[>1u'; "# + HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.running, process: process)
        let running = try #require(try host.currentAgent())
        let app = try host.control()
        defer { app.close() }

        app.send(steer(.interrupt, for: running))

        #expect(relay.output(until: "[27u").contains("^[[27u"))
        #expect(try host.currentAgent()?.state == .idle)
    }

    @Test func aStopEndsTheAgentAndTheProgramRunsOn() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.running, process: process)
        let running = try #require(try host.currentAgent())
        let watcher = try host.control()
        defer { watcher.close() }

        watcher.send(steer(.stop, for: running, ago: 30))

        #expect(watcher.agents(count: 2).last == .some(nil))
        #expect(host.isRunning)
    }
}
