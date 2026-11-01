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
}
