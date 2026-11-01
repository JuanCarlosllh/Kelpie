import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

struct SessionHostTests {
    private let reset = "\u{1B}c\u{1B}[3J"

    @Test func aSecondRelayGetsTheMarkerInTheSnapshotAndTheHostHasItsOwnSession() throws {
        let host = try HostFixture.start(command: "echo marker-one; exec sleep 300")
        defer { host.end() }
        let first = try host.client()
        first.hello()
        #expect(first.output(until: "marker-one").contains("marker-one"))
        first.close()

        let second = try host.client()
        defer { second.close() }
        second.hello()
        let frames = second.frames { !$0.isEmpty }

        guard case let .output(bytes)? = frames.first else {
            Issue.record("the first frame was not output: \(frames)")
            return
        }
        #expect((String(bytes: bytes, encoding: .utf8) ?? "").hasPrefix(reset))
        #expect(second.output(until: "marker-one").contains("marker-one"))
        let record = try #require(host.record)
        #expect(getsid(record.hostPID) != getsid(0))
        #expect(record.command == "echo marker-one; exec sleep 300")
    }

    @Test func theHostRunsOnAfterItsClientCloses() throws {
        let host = try HostFixture.start(command: "exec sleep 300")
        defer { host.end() }
        let client = try host.client()
        client.hello()
        client.close()

        usleep(300_000)

        #expect(host.isRunning)
        #expect(FileManager.default.fileExists(atPath: host.socketPath))
        #expect(host.record != nil)
    }

    @Test func anExitWithNoClientKeepsTheSnapshotAndTheCodeUntilTheFirstRelay() throws {
        let host = try HostFixture.start(command: "echo marker-two; exit 7")
        defer { host.end() }
        let child = try #require(host.record?.childPID)
        #expect(host.wait(for: { kill(child, 0) != 0 }, timeout: .seconds(5)))
        usleep(200_000)
        #expect(host.isRunning)

        let client = try host.client()
        defer { client.close() }
        client.hello()
        let frames = client.frames { SessionClient.exitCode(in: $0) != nil }

        #expect(SessionClient.text(of: frames).contains("marker-two"))
        #expect(SessionClient.exitCode(in: frames) == 7)
        #expect(host.waitForExit(timeout: .seconds(3)))
        #expect(!FileManager.default.fileExists(atPath: host.socketPath))
        #expect(!FileManager.default.fileExists(atPath: host.recordPath))
    }

    /// Quitting a resumed agent must leave the user in a shell, not close the tab with an exit code.
    @Test func afterTheResumedAgentExitsTheTabRunsTheLoginShell() throws {
        let launch = TerminalLaunch.resuming("sh -c 'echo ran; exit 3'", in: "/tmp")
        let host = try HostFixture.start(command: launch.command)
        defer { host.end() }
        let child = try #require(host.record?.childPID)
        let relay = try host.client()
        defer { relay.close() }
        relay.hello()

        #expect(relay.output(until: "ran").contains("ran"))
        #expect(host.wait(for: { ProcessArguments.of(child)?.arguments == ["-sh"] }, timeout: .seconds(5)))
        #expect(SessionClient.exitCode(in: relay.frames(timeout: .milliseconds(300)) { _ in false }) == nil)
        #expect(host.isRunning)
        #expect(launch.workingDirectory == "/tmp")
    }

    @Test func endHangsUpThenKillsAChildThatIgnoresHangUpAndRemovesTheFiles() throws {
        let host = try HostFixture.start(command: "trap '' HUP; echo ready; exec sleep 300")
        defer { host.end() }
        let child = try #require(host.record?.childPID)
        let client = try host.client()
        defer { client.close() }
        client.hello()
        #expect(client.output(until: "ready").contains("ready"))

        let started = ContinuousClock.now
        client.send(.end)

        #expect(host.waitForExit(timeout: .seconds(6)))
        let elapsed = ContinuousClock.now - started
        #expect(elapsed >= .milliseconds(1500), "the child ignored HUP, so only the SIGKILL after 2 s can have ended it")
        #expect(kill(child, 0) != 0 || errno == ESRCH)
        #expect(!FileManager.default.fileExists(atPath: host.socketPath))
        #expect(!FileManager.default.fileExists(atPath: host.recordPath))
    }

    @Test func termEndsTheSessionWithAHangUpFirst() throws {
        let host = try HostFixture.start(command: "echo ready; exec sleep 300")
        defer { host.end() }
        let child = try #require(host.record?.childPID)
        let client = try host.client()
        defer { client.close() }
        client.hello()
        #expect(client.output(until: "ready").contains("ready"))

        let started = ContinuousClock.now
        kill(host.pid, SIGTERM)

        #expect(host.waitForExit(timeout: .seconds(4)))
        #expect(ContinuousClock.now - started < .milliseconds(1500), "sleep honours HUP, so the kill timer must not be needed")
        #expect(kill(child, 0) != 0)
        #expect(!FileManager.default.fileExists(atPath: host.socketPath))
    }

    @Test func aClientThatNeverReadsDoesNotBlockTheChildAndThenGetsAFreshSnapshot() throws {
        let folder = SessionFolder()
        let done = folder.root + "/done"
        let host = try HostFixture.start(
            command: "head -c 10485760 /dev/zero | tr '\\0' x; echo; echo marker-done; touch \"$KELPIE_TEST_DONE\"; exec sleep 300",
            environment: ["KELPIE_TEST_DONE": done],
        )
        defer {
            host.end()
            folder.remove()
        }
        let client = try host.client()
        defer { client.close() }
        client.hello()

        #expect(host.wait(for: { FileManager.default.fileExists(atPath: done) }, timeout: .seconds(20)), "the child must finish writing while nobody reads")

        let text = client.output(timeout: .seconds(20), until: "marker-done")
        let resets = text.components(separatedBy: reset).count - 1
        #expect(resets >= 2, "the backlog over the limit must be replaced by a new snapshot")
        #expect(text.contains("marker-done"))
    }

    @Test func terminalQueriesAreAnsweredOnlyWhileNoRelayIsAttached() throws {
        let folder = SessionFolder()
        let goFile = folder.root + "/go"
        let script = """
        printf '\\033[6n'; if read -r -s -t 3 -n 6 reply; then echo answer:yes; else echo answer:no; fi
        until [ -e "$KELPIE_TEST_GO" ]; do sleep 0.1; done
        printf '\\033[6n'; if read -r -s -t 2 -n 6 reply; then echo second:yes; else echo second:no; fi
        exec sleep 300
        """
        let host = try HostFixture.start(command: script, environment: ["KELPIE_TEST_GO": goFile])
        defer {
            host.end()
            folder.remove()
        }
        usleep(500_000)

        let client = try host.client()
        defer { client.close() }
        client.hello()
        #expect(client.output(until: "answer:").contains("answer:yes"))
        FileManager.default.createFile(atPath: goFile, contents: nil)

        #expect(client.output(timeout: .seconds(6), until: "second:").contains("second:no"))
    }

    @Test func theFolderIsPrivateAndTheFilesAreOwnerOnly() throws {
        let host = try HostFixture.start(command: "exec sleep 300")
        defer { host.end() }

        #expect(try mode(of: host.folder.sessions) == 0o700)
        #expect(try mode(of: host.socketPath) == 0o600)
        #expect(try mode(of: host.recordPath) == 0o600)
    }

    @Test func aHelloWithAnotherVersionIsRefused() throws {
        let host = try HostFixture.start(command: "exec sleep 300")
        defer { host.end() }
        let client = try host.client()
        defer { client.close() }

        client.hello(version: 2)

        #expect(client.waitForClose())
        #expect(host.isRunning)
    }

    private func mode(of path: String) throws -> mode_t {
        var info = stat()
        try #require(lstat(path, &info) == 0)
        return info.st_mode & 0o777
    }
}
