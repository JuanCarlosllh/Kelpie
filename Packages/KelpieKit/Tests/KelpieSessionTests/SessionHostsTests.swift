import Darwin
import Foundation
import KelpieCore
@testable import KelpieSession
import Testing

@MainActor
struct SessionHostsTests {
    @Test func theRelayLaunchQuotesPathsWithSpacesAndQuotesSoBashRunsIt() throws {
        let folder = SessionFolder()
        defer { folder.remove() }
        let sessions = folder.root + "/it's a sessions folder"
        let hosts = try SessionHosts(folder: sessions, fallback: folder.root + "/fallback", executable: SessionExecutable.path)
        let session = SessionID.random()
        let launch = hosts.relay(
            TerminalLaunch(command: "echo \"it's $KELPIE_TEST_MARK\"; exec sleep 300", workingDirectory: folder.root, environment: [:]),
            session: session,
        )

        let terminal = try PTYChild.spawn(
            path: "/bin/bash",
            arguments: ["bash", "-c", launch.command ?? ""],
            environment: PTYChild.defaultEnvironment + ["KELPIE_TEST_MARK=quoted ok", "SHELL=/bin/sh"],
            cwd: folder.root,
        )
        defer {
            if let record = hosts.running().first {
                killpg(record.childPID, SIGKILL)
                kill(record.hostPID, SIGKILL)
            }
            terminal.end()
        }

        #expect(terminal.read(until: "it's quoted ok"))
        #expect(hosts.running().map(\.id) == [session])
        #expect(launch.workingDirectory == folder.root)
    }

    @Test func runningListsLiveHostsAndRemovesStaleSocketsAndRecords() throws {
        let host = try HostFixture.start(command: "exec sleep 300")
        defer { host.end() }
        let hosts = try SessionHosts(folder: host.folder.sessions, fallback: host.folder.root + "/fallback", executable: SessionExecutable.path)
        let stale = SessionID.random()
        let staleSocket = SessionRecord.socketPath(in: host.folder.sessions, id: stale)
        let staleRecord = SessionRecord.recordPath(in: host.folder.sessions, id: stale)
        try close(SessionSocket.listen(at: staleSocket))
        FileManager.default.createFile(atPath: staleRecord, contents: Data("{}".utf8))

        let records = hosts.running()

        #expect(records.map(\.id) == [host.id])
        #expect(records.first?.hostPID == host.pid)
        #expect(!FileManager.default.fileExists(atPath: staleSocket))
        #expect(!FileManager.default.fileExists(atPath: staleRecord))
    }

    @Test func endStopsAHost() throws {
        let host = try HostFixture.start(command: "exec sleep 300")
        defer { host.end() }
        let hosts = try SessionHosts(folder: host.folder.sessions, fallback: host.folder.root + "/fallback", executable: SessionExecutable.path)

        hosts.end(host.id)

        #expect(host.waitForExit(timeout: .seconds(4)))
        #expect(!FileManager.default.fileExists(atPath: host.socketPath))
        #expect(!FileManager.default.fileExists(atPath: host.recordPath))
    }

    @Test func aSecondInstanceOnTheSameFolderIsRefused() throws {
        let folder = SessionFolder()
        defer { folder.remove() }
        let first = try SessionHosts(folder: folder.sessions, fallback: folder.root + "/fallback", executable: SessionExecutable.path)

        #expect(throws: SessionHostsError.locked(folder: folder.sessions)) {
            try SessionHosts(folder: folder.sessions, fallback: folder.root + "/fallback", executable: SessionExecutable.path)
        }
        _ = first
    }

    @Test func aSocketPathOverTheLimitFallsBackToAShortPrivateFolder() throws {
        let folder = SessionFolder()
        defer { folder.remove() }
        let long = folder.root + "/" + String(repeating: "a", count: 90)
        let fallback = folder.root + "/short"

        let hosts = try SessionHosts(folder: long, fallback: fallback, executable: SessionExecutable.path)

        #expect(hosts.folder == fallback)
        var info = stat()
        #expect(lstat(fallback, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o700)
        #expect(info.st_uid == getuid())
        #expect(!FileManager.default.fileExists(atPath: long))
    }

    @Test func aFolderOpenToOthersIsRefused() throws {
        let folder = SessionFolder()
        defer { folder.remove() }
        #expect(mkdir(folder.sessions, 0o755) == 0)

        #expect(throws: SessionHostsError.insecureFolder(folder.sessions)) {
            try SessionHosts(folder: folder.sessions, fallback: folder.root + "/fallback", executable: SessionExecutable.path)
        }
    }

    @Test func quotingKeepsSingleQuotesIntact() {
        #expect(SessionHosts.quoted("it's") == #"'it'\''s'"#)
        #expect(SessionHosts.quoted("plain") == "'plain'")
    }
}
