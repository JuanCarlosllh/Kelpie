import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

struct RelayTests {
    @Test func withNoHostTheRelayStartsOneAndTheChildSeesTheRelayEnvironmentAndFolder() throws {
        let relay = try RelayFixture.attach(
            command: "echo \"mark=$KELPIE_TEST_MARK\"; pwd; exec sleep 300",
            environment: ["KELPIE_TEST_MARK=xyz"],
            cwd: "/private/tmp",
        )
        defer { relay.end() }

        #expect(relay.terminal.read(until: "/private/tmp"))
        let text = relay.text
        #expect(text.contains("mark=xyz"))
        #expect(text.contains("/private/tmp"))
        let record = try #require(relay.record)
        #expect(record.folder == "/private/tmp")
        #expect(getsid(record.hostPID) == record.hostPID)
    }

    @Test func typedKeysReachTheChild() throws {
        let relay = try RelayFixture.attach(command: "read -r line; echo \"got:$line\"; exec sleep 300")
        defer { relay.end() }
        #expect(relay.wait(for: { relay.record != nil }))

        #expect(write(relay.terminal.primary, "hello\r", 6) == 6)

        #expect(relay.terminal.read(until: "got:hello"))
    }

    @Test func aResizeOnTheRelayDeviceChangesTheChildSize() throws {
        let relay = try RelayFixture.attach(command: "stty size; read x; stty size; exec sleep 300", cols: 80, rows: 24)
        defer { relay.end() }
        #expect(relay.terminal.read(until: "24 80"))

        var size = winsize(ws_row: 40, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        #expect(ioctl(relay.terminal.primary, TIOCSWINSZ, &size) == 0)
        usleep(200_000)
        #expect(write(relay.terminal.primary, "\r", 1) == 1)

        #expect(relay.terminal.read(until: "40 120"))
    }

    @Test func onExitTheRelayPrintsTheCodeAndExitsWithIt() throws {
        let relay = try RelayFixture.attach(command: "exit 3")
        defer { relay.end() }

        #expect(relay.terminal.read(until: "\u{1B}]133;D;3\u{07}"))
        #expect(relay.text.hasPrefix("\u{1B}]133;C\u{07}"), "Ghostty needs the start marker before it reports the exit")
        #expect(relay.exitStatus(timeout: .seconds(5)) == 3)
    }

    @Test func whenTheHostDiesTheRelayReconnectsForTwoSecondsAndNeverCreatesAHost() throws {
        let relay = try RelayFixture.attach(command: "echo ready; exec sleep 300")
        defer { relay.end() }
        #expect(relay.terminal.read(until: "ready"))
        let record = try #require(relay.record)
        let recordDate = try FileManager.default.attributesOfItem(atPath: relay.recordPath)[.modificationDate] as? Date

        kill(record.hostPID, SIGKILL)
        killpg(record.childPID, SIGKILL)
        let started = ContinuousClock.now

        #expect(relay.terminal.read(until: "session ended", timeout: .seconds(6)))
        #expect(ContinuousClock.now - started >= .milliseconds(1800))
        #expect(relay.exitStatus(timeout: .seconds(5)) == 1)
        #expect(relay.record?.hostPID == record.hostPID, "a dropped connection must never create a new host")
        #expect(try FileManager.default.attributesOfItem(atPath: relay.recordPath)[.modificationDate] as? Date == recordDate)
    }

    /// A shutdown can end the hosts before Kelpie quits. An exit code would make the next launch drop the tab.
    @Test func aHostEndedBySigtermLeavesTheTabAsALostSessionWithNoExitCode() throws {
        let relay = try RelayFixture.attach(command: "echo ready; exec sleep 300")
        defer { relay.end() }
        #expect(relay.terminal.read(until: "ready"))
        let record = try #require(relay.record)

        kill(record.hostPID, SIGTERM)

        #expect(relay.terminal.read(until: "session ended", timeout: .seconds(6)))
        #expect(!relay.text.contains("\u{1B}]133;D"))
    }
}

final class RelayFixture {
    let folder: SessionFolder
    let id: SessionID
    let terminal: PTYChild
    private var status: Int32?

    var recordPath: String { SessionRecord.recordPath(in: folder.sessions, id: id) }

    private init(folder: SessionFolder, id: SessionID, terminal: PTYChild) {
        self.folder = folder
        self.id = id
        self.terminal = terminal
    }

    /// Runs `kelpie-session attach` on a terminal device, as Ghostty does, so keys and resizes travel the real path.
    static func attach(command: String?, environment: [String] = [], cwd: String? = nil, cols: UInt16 = 80, rows: UInt16 = 24) throws -> RelayFixture {
        let folder = SessionFolder()
        let id = SessionID.random()
        let arguments = ["kelpie-session", "attach", folder.sessions, id.rawValue] + (command.map { [$0] } ?? [])
        let variables = ["PATH=/usr/bin:/bin:/usr/sbin:/sbin", "TERM=xterm-256color", "HOME=\(folder.root)", "SHELL=/bin/sh"] + environment
        let terminal = try PTYChild.spawn(
            path: SessionExecutable.path,
            arguments: arguments,
            environment: variables,
            cwd: cwd ?? folder.root,
            cols: cols,
            rows: rows,
        )
        return RelayFixture(folder: folder, id: id, terminal: terminal)
    }

    var record: SessionRecord? {
        guard let data = FileManager.default.contents(atPath: recordPath) else { return nil }
        return try? JSONDecoder().decode(SessionRecord.self, from: data)
    }

    var text: String {
        String(bytes: terminal.received, encoding: .utf8) ?? ""
    }

    func wait(for condition: () -> Bool, timeout: Duration = .seconds(5)) -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return true }
            usleep(50000)
        }
        return condition()
    }

    func exitStatus(timeout: Duration) -> Int32? {
        if let status { return status }
        let deadline = ContinuousClock.now + timeout
        var raw: Int32 = 0
        while ContinuousClock.now < deadline {
            let result = waitpid(terminal.pid, &raw, WNOHANG)
            if result == terminal.pid {
                status = (raw & 0x7F) == 0 ? (raw >> 8) & 0xFF : 128 + (raw & 0x7F)
                return status
            }
            usleep(50000)
        }
        return nil
    }

    func end() {
        if let record {
            killpg(record.childPID, SIGKILL)
            kill(record.hostPID, SIGKILL)
        }
        if status == nil { terminal.end() } else { close(terminal.primary) }
        folder.remove()
    }
}
