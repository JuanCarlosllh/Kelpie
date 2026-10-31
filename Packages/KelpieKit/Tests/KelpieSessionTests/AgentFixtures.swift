import Foundation
import KelpieCore
import KelpieSession
import Testing

/// The agent is a background `sleep` in the host command, so its controlling terminal is the host terminal, as for Claude Code.
extension HostFixture {
    static let agentCommand = #"sleep 300 & echo "agent=$!=end"; exec sleep 600"#

    func agentProcess() throws -> (relay: SessionClient, process: Int32) {
        let relay = try client()
        relay.hello()
        let text = relay.output(until: "=end")
        let match = try #require(text.firstMatch(of: /agent=(\d+)=end/))
        return try (relay, #require(Int32(match.1)))
    }

    /// Sends one report as the report mode does, and tells whether the host closed the connection after it.
    @discardableResult
    func report(_ change: AgentChange, process: Int32, session: String = "s1") throws -> Bool {
        let reporter = try client()
        defer { reporter.close() }
        reporter.hello(role: .reporter)
        reporter.send(.report(AgentReport(kind: AgentKind(rawValue: "claude"), agentSession: session, processID: process, change: change)))
        return reporter.waitForClose()
    }

    func control() throws -> SessionClient {
        let watcher = try client()
        watcher.hello(role: .control)
        return watcher
    }

    /// The first frame a control client gets is the current status, so a fresh client reads the state.
    func currentAgent() throws -> AgentStatus? {
        let watcher = try control()
        defer { watcher.close() }
        return watcher.agents(count: 1).first ?? nil
    }
}

extension SessionClient {
    func agents(count: Int) -> [AgentStatus?] {
        let frames = frames { frames in frames.count { if case .agent = $0 { true } else { false } } >= count }
        return frames.compactMap { if case let .agent(status) = $0 { status } else { nil } }
    }
}
