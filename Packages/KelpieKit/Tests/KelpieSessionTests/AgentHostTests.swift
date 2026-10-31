import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

struct AgentHostTests {
    private let claude = AgentKind(rawValue: "claude")

    @discardableResult
    private func report(_ change: AgentChange, process: Int32, to host: HostFixture, session: String = "s1") throws -> Bool {
        let reporter = try host.client()
        defer { reporter.close() }
        reporter.hello(role: .reporter)
        reporter.send(.report(AgentReport(kind: claude, agentSession: session, processID: process, change: change)))
        return reporter.waitForClose()
    }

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

        #expect(try report(.running, process: process, to: host))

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
        try report(.waiting, process: process, to: host)

        kill(process, SIGKILL)

        #expect(watcher.agents(count: 3).last == .some(nil))
        let child = try #require(host.record?.childPID)
        #expect(kill(child, 0) == 0)
        #expect(host.isRunning)
    }

    @Test func aProcessOutsideTheTerminalIsIgnored() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, _) = try host.agentProcess()
        defer { relay.close() }

        #expect(try report(.running, process: getpid(), to: host))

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

        try report(.running, process: gone.processIdentifier, to: host)

        #expect(try host.currentAgent() == nil)
    }

    /// No hook runs between a permission grant and the tool run, so the answer key from the tab ends the wait.
    @Test func aKeyFromTheTabAnswersAWaitingAgentButAFocusReportDoesNot() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try report(.waiting, process: process, to: host)

        relay.send(.input(Array("\u{1B}[I".utf8)))
        #expect(try host.currentAgent()?.state == .waiting)

        relay.send(.input([0x0D]))
        #expect(try host.currentAgent()?.state == .running)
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
