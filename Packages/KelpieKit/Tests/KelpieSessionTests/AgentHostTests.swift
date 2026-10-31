import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

/// The agent is a background `sleep` in the host command, so its controlling terminal is the host terminal, as for Claude Code.
struct AgentHostTests {
    private let claude = AgentKind(rawValue: "claude")
    private let agentCommand = #"sleep 300 & echo "agent=$!=end"; exec sleep 600"#

    private func agentProcess(of host: HostFixture) throws -> (relay: SessionClient, process: Int32) {
        let relay = try host.client()
        relay.hello()
        let text = relay.output(until: "=end")
        let match = try #require(text.firstMatch(of: /agent=(\d+)=end/))
        return try (relay, #require(Int32(match.1)))
    }

    @discardableResult
    private func report(_ change: AgentChange, process: Int32, to host: HostFixture, session: String = "s1") throws -> Bool {
        let reporter = try host.client()
        defer { reporter.close() }
        reporter.hello(role: .reporter)
        reporter.send(.report(AgentReport(kind: claude, agentSession: session, processID: process, change: change)))
        return reporter.waitForClose()
    }

    private func control(of host: HostFixture) throws -> SessionClient {
        let client = try host.client()
        client.hello(role: .control)
        return client
    }

    private func agents(from client: SessionClient, count: Int) -> [AgentStatus?] {
        let frames = client.frames { frames in frames.count { if case .agent = $0 { true } else { false } } >= count }
        return frames.compactMap { if case let .agent(status) = $0 { status } else { nil } }
    }

    /// The first frame a control client gets is the current status, so a fresh client reads the state.
    private func current(of host: HostFixture) throws -> AgentStatus? {
        let client = try control(of: host)
        defer { client.close() }
        return agents(from: client, count: 1).first ?? nil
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
        let host = try HostFixture.start(command: agentCommand)
        defer { host.end() }
        let (relay, process) = try agentProcess(of: host)
        defer { relay.close() }
        let watcher = try control(of: host)
        defer { watcher.close() }
        #expect(agents(from: watcher, count: 1) == [nil])

        #expect(try report(.running, process: process, to: host))

        let statuses = agents(from: watcher, count: 2)
        #expect(statuses.count == 2)
        #expect(statuses.last??.state == .running)
        #expect(statuses.last??.processID == process)
        #expect(try current(of: host)?.state == .running)
    }

    @Test func killingTheAgentClearsItAndTheProgramRunsOn() throws {
        let host = try HostFixture.start(command: agentCommand)
        defer { host.end() }
        let (relay, process) = try agentProcess(of: host)
        defer { relay.close() }
        let watcher = try control(of: host)
        defer { watcher.close() }
        try report(.waiting, process: process, to: host)

        kill(process, SIGKILL)

        #expect(agents(from: watcher, count: 3).last == .some(nil))
        let child = try #require(host.record?.childPID)
        #expect(kill(child, 0) == 0)
        #expect(host.isRunning)
    }

    @Test func aProcessOutsideTheTerminalIsIgnored() throws {
        let host = try HostFixture.start(command: agentCommand)
        defer { host.end() }
        let (relay, _) = try agentProcess(of: host)
        defer { relay.close() }

        #expect(try report(.running, process: getpid(), to: host))

        #expect(try current(of: host) == nil)
    }

    @Test func aProcessThatAlreadyExitedShowsNoAgent() throws {
        let host = try HostFixture.start(command: agentCommand)
        defer { host.end() }
        let (relay, _) = try agentProcess(of: host)
        defer { relay.close() }
        let gone = Process()
        gone.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try gone.run()
        gone.waitUntilExit()

        try report(.running, process: gone.processIdentifier, to: host)

        #expect(try current(of: host) == nil)
    }

    /// No hook runs between a permission grant and the tool run, so the answer key from the tab ends the wait.
    @Test func aKeyFromTheTabAnswersAWaitingAgentButAFocusReportDoesNot() throws {
        let host = try HostFixture.start(command: agentCommand)
        defer { host.end() }
        let (relay, process) = try agentProcess(of: host)
        defer { relay.close() }
        try report(.waiting, process: process, to: host)

        relay.send(.input(Array("\u{1B}[I".utf8)))
        #expect(try current(of: host)?.state == .waiting)

        relay.send(.input([0x0D]))
        #expect(try current(of: host)?.state == .running)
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
