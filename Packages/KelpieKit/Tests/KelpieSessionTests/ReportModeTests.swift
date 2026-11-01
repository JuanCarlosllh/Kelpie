import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

/// Runs the real `kelpie-session report`, as a Claude Code hook does.
struct ReportModeTests {
    private struct Run {
        let status: Int32
        let output: String
        let duration: Duration
    }

    private func hook(_ event: String) -> String {
        #"{"session_id":"s1","transcript_path":"/tmp/t.jsonl","cwd":"/tmp","hook_event_name":"\#(event)"}"#
    }

    private func report(_ arguments: [String], input: String, socket: String?, environment: [String: String] = [:]) throws -> Run {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: SessionExecutable.path)
        process.arguments = ["report"] + arguments
        process.environment = ["PATH": "/usr/bin:/bin"].merging(socket.map { [AgentReporter.socketVariable: $0] } ?? [:]) { $1 }
            .merging(environment) { $1 }
        let stdin = Pipe()
        let output = Pipe()
        process.standardInput = stdin
        process.standardOutput = output
        process.standardError = output
        let started = ContinuousClock.now
        try process.run()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        process.waitUntilExit()
        let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return Run(status: process.terminationStatus, output: text, duration: ContinuousClock.now - started)
    }

    /// Claude Code runs the next hook only after this one exits, so the host must hold the report by then.
    @Test func whenTheToolExitsTheHostAlreadyHoldsTheReport() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, agent) = try host.agentProcess()
        defer { relay.close() }

        let run = try report(["claude", String(agent)], input: hook("UserPromptSubmit"), socket: host.socketPath)

        #expect(run.status == 0)
        #expect(run.output.isEmpty)
        #expect(try host.currentAgent()?.state == .running)
    }

    /// Claude Code gives no hook its own flags, so the report reads them from the agent process.
    @Test func theReportCarriesTheFlagsOfTheAgentProcessAndItsProjectFolder() throws {
        let host = try HostFixture.start(command: #"bash -c 'sleep 300; :' bash --chrome 'a prompt' & echo "agent=$!=end"; exec sleep 600"#)
        defer { host.end() }
        let (relay, agent) = try host.agentProcess()
        defer { relay.close() }

        _ = try report(["claude", String(agent)], input: hook("SessionStart"), socket: host.socketPath, environment: ["CLAUDE_PROJECT_DIR": "/work/app"])

        let status = try host.currentAgent()
        #expect(status?.options == ["--chrome"])
        #expect(status?.folder == "/work/app")
    }

    @Test func reportsInARowApplyInOrder() throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, agent) = try host.agentProcess()
        defer { relay.close() }

        for event in ["UserPromptSubmit", "Stop", "UserPromptSubmit", "Stop"] {
            _ = try report(["claude", String(agent)], input: hook(event), socket: host.socketPath)
        }

        #expect(try host.currentAgent()?.state == .done)
    }

    @Test func withNoHostInTheEnvironmentTheToolExitsQuietly() throws {
        let run = try report(["claude", "4242"], input: hook("Stop"), socket: nil)

        #expect(run.status == 0)
        #expect(run.output.isEmpty)
    }

    @Test(arguments: [(["codex", "4242"], "{}"), (["claude", "4242"], "not json"), (["claude"], "{}"), ([], "")] as [([String], String)])
    func unknownKindsAndBadDataExitQuietly(arguments: [String], input: String) throws {
        let folder = SessionFolder()
        defer { folder.remove() }

        let run = try report(arguments, input: input, socket: folder.root + "/none.sock")

        #expect(run.status == 0)
        #expect(run.output.isEmpty)
    }

    /// A host that is stuck must never hold Claude Code up.
    @Test func aHostThatNeverAnswersCostsAtMostOneSecond() throws {
        let folder = SessionFolder()
        defer { folder.remove() }
        let path = folder.root + "/stuck.sock"
        let listener = try SessionSocket.listen(at: path)
        defer { close(listener) }

        let run = try report(["claude", "4242"], input: hook("Stop"), socket: path)

        #expect(run.status == 0)
        #expect(run.duration < .milliseconds(1500))
    }

    @Test func aSocketThatNobodyServesExitsAtOnce() throws {
        let folder = SessionFolder()
        defer { folder.remove() }

        let run = try report(["claude", "4242"], input: hook("Stop"), socket: folder.root + "/none.sock")

        #expect(run.status == 0)
        #expect(run.duration < .milliseconds(500))
    }
}
