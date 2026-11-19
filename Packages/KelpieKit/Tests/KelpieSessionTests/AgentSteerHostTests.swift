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

    /// Draws Claude Code's agent panel with a subagent shown, moves through it as Claude Code 2.1.328 does, and names who gets a message.
    private static let panel = #"""
    import os, sys, tty
    tty.setraw(0)
    os.write(1, b"\033[?2004h")
    shown, focus, buffer, pasted = "helper", "prompt", b"", None
    def draw():
        rows = [("main", focus == 0), ("helper", focus == 1)]
        lines = ["> Message @" + shown] + [("\u276f " if selected else "  ") + ("\u23fa " if name == shown else "\u25ef ") + name for name, selected in rows]
        os.write(1, ("\033[2J\033[H" + "\r\n".join(lines) + "\r\n").encode())
    draw()
    while True:
        buffer += os.read(0, 1024)
        while buffer:
            if buffer.startswith(b"\033[200~"):
                end = buffer.find(b"\033[201~")
                if end < 0: break
                pasted, buffer = buffer[6:end].decode(), buffer[end + 6:]
            elif buffer.startswith(b"\033[B"):
                focus, buffer = {"prompt": "panel", "panel": 0, 0: 1, 1: 1}[focus], buffer[3:]
            elif buffer.startswith(b"\033[A"):
                focus, buffer = {"prompt": "prompt", "panel": "prompt", 0: "panel", 1: 0}[focus], buffer[3:]
            elif buffer.startswith(b"\r"):
                buffer = buffer[1:]
                if pasted is not None:
                    os.write(1, ("got[" + shown + ":" + pasted + "]\r\n").encode()); pasted = None
                elif focus in (0, 1):
                    shown = ["main", "helper"][focus]
            else:
                buffer = buffer[1:]
            draw()
    """#

    /// Claude Code types into whichever agent its panel shows, and Escape would stop that subagent, so the host selects the main row first.
    @Test func aMessageReachesTheMainAgentWhenTheTerminalShowsASubagent() throws {
        let script = FileManager.default.temporaryDirectory.appending(path: "panel-\(UUID().uuidString).py")
        try Data(Self.panel.utf8).write(to: script)
        defer { try? FileManager.default.removeItem(at: script) }
        let host = try HostFixture.start(command: #"sleep 300 & echo "agent=$!=end"; exec /usr/bin/python3 "# + script.path)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        _ = relay.output(until: "\u{23FA} helper")
        try host.report(.done, process: process)
        let done = try #require(try host.currentAgent())
        let app = try host.control()
        defer { app.close() }

        app.send(steer(.type("fix it"), for: done))

        #expect(relay.output(until: "got[").contains("got[main:fix it]"))
    }
}
