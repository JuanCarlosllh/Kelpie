import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

struct AgentHostTests {
    @Test func theProgramFindsItsHostAndTheReportTool() throws {
        let host = try HostFixture.start(command: #"echo "sock=$KELPIE_SESSION_SOCKET=end"; "#
            + #"echo "tool=$(basename "$KELPIE_SESSION_TOOL")=$([ -x "$KELPIE_SESSION_TOOL" ] && echo yes)=end"; exec sleep 300"#)
        defer { host.end() }
        let relay = try host.client()
        defer { relay.close() }
        relay.hello()

        let text = relay.output(until: "yes=end")

        #expect(text.contains("sock=\(host.socketPath)=end"))
        #expect(text.contains("tool=kelpie-session=yes=end"))
    }

    @Test func aReportReachesAControlClientAndTheHostClosesTheReporter() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let watcher = try host.control()
        defer { watcher.close() }
        #expect(watcher.agents(count: 1) == [nil])

        #expect(try host.report(.running, process: process))

        let statuses = watcher.agents(count: 2)
        #expect(statuses.count == 2)
        #expect(statuses.last??.state == .running)
        #expect(statuses.last??.processID == process)
        #expect(try host.currentAgent()?.state == .running)
    }

    @Test func killingTheAgentClearsItAndTheProgramRunsOn() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let watcher = try host.control()
        defer { watcher.close() }
        try host.report(.waiting, process: process)

        kill(process, SIGKILL)

        #expect(watcher.agents(count: 3).last == .some(nil))
        let child = try #require(host.record?.childPID)
        #expect(kill(child, 0) == 0)
        #expect(host.isRunning)
    }

    /// The app keeps a resume point for an agent that its host's end killed, so no clear may reach it first.
    @Test func anAgentKilledByTheEndOfItsHostIsNotCleared() throws {
        let host = try HostFixture.start(command: #"sleep 300 & echo "agent=$!=end"; trap '' HUP; while :; do sleep 1; done"#)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let watcher = try host.control()
        defer { watcher.close() }
        try host.report(.running, process: process)
        #expect(watcher.agents(count: 2).last??.state == .running)

        kill(host.pid, SIGTERM)

        #expect(host.waitForExit(timeout: .seconds(4)))
        #expect(kill(process, 0) != 0)
        #expect(watcher.agents(count: 3).count == 2)
    }

    @Test func aProcessOutsideTheTerminalIsIgnored() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, _) = try host.agentProcess()
        defer { relay.close() }

        #expect(try host.report(.running, process: getpid()))

        #expect(try host.currentAgent() == nil)
    }

    @Test func aProcessThatAlreadyExitedShowsNoAgent() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, _) = try host.agentProcess()
        defer { relay.close() }
        let gone = Process()
        gone.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try gone.run()
        gone.waitUntilExit()

        try host.report(.running, process: gone.processIdentifier)

        #expect(try host.currentAgent() == nil)
    }

    /// No hook runs between a permission grant and the tool run, so the answer key from the tab ends the wait.
    @Test func aKeyFromTheTabAnswersAWaitingAgentButAFocusReportDoesNot() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.waiting, process: process)

        relay.send(.input(Array("\u{1B}[I".utf8)))
        #expect(try host.currentAgent()?.state == .waiting)

        relay.send(.input([0x0D]))
        #expect(try host.currentAgent()?.state == .running)
    }

    @Test func escapeFromTheTabInterruptsARunningAgent() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.running, process: process)

        relay.send(.input([0x1B]))

        #expect(try host.currentAgent()?.state == .idle)
    }

    /// The report socket is in the environment of every program in the terminal, so a reporter must not type or end.
    @Test func aReporterCannotTypeIntoOrEndTheSession() throws {
        let host = try HostFixture.start(command: "exec cat")
        defer { host.end() }
        let relay = try host.client()
        defer { relay.close() }
        relay.hello()
        let reporter = try host.client()
        defer { reporter.close() }
        reporter.hello(role: .reporter)

        reporter.send(.input(Array("leaked\r".utf8)))
        reporter.send(.end)
        usleep(300_000)
        relay.send(.input(Array("typed\r".utf8)))

        let text = relay.output(until: "typed")
        #expect(text.contains("typed"))
        #expect(!text.contains("leaked"))
        #expect(host.isRunning)
    }

    private func answer(_ keys: String, to wait: AgentStatus, session: String = "s1", ago: TimeInterval = 0, next: AgentState = .running) -> SessionFrame {
        .answer(AgentAnswer(agentSession: session, since: wait.since.addingTimeInterval(-ago), reply: AgentReply(keys: Array(keys.utf8), next: next)))
    }

    /// A late click must never type into the prompt, so only an answer for the open wait reaches the terminal.
    @Test func onlyAnAnswerForTheOpenWaitTypesItsKeysAndEndsTheWait() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.waiting, process: process)
        let wait = try #require(try host.currentAgent())
        let app = try host.control()
        defer { app.close() }

        app.send(answer("stale-session", to: wait, session: "other"))
        app.send(answer("stale-wait", to: wait, ago: 5))
        app.send(answer("stale-state", to: wait, next: .waiting))
        app.send(answer("fresh", to: wait))
        let typed = relay.output(until: "fresh")
        app.send(answer("again", to: wait))
        usleep(300_000)
        relay.send(.input(Array("done".utf8)))
        let later = relay.output(until: "done")

        #expect(typed.contains("fresh"))
        #expect(!typed.contains("stale"))
        #expect(!later.contains("again"))
        #expect(try host.currentAgent()?.state == .running)
        #expect(try host.currentAgent()?.detail.question == nil)
    }

    /// Claude Code ends the turn after Deny without a Stop hook, so the answer itself says the agent is idle.
    @Test func aDenyLeavesTheAgentIdle() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.waiting, process: process)
        let wait = try #require(try host.currentAgent())
        let app = try host.control()
        defer { app.close() }

        app.send(answer("3", to: wait, next: .idle))
        _ = relay.output(until: "3")

        #expect(try host.currentAgent()?.state == .idle)
    }

    @Test func aReporterCannotAnswer() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.waiting, process: process)
        let wait = try #require(try host.currentAgent())
        let reporter = try host.client()
        defer { reporter.close() }
        reporter.hello(role: .reporter)

        reporter.send(answer("sneaky", to: wait))
        usleep(300_000)
        let state = try host.currentAgent()?.state
        relay.send(.input(Array("typed".utf8)))

        #expect(state == .waiting)
        #expect(!relay.output(until: "typed").contains("sneaky"))
    }
}
