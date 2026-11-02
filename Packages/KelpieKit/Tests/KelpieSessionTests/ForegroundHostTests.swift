import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

struct ForegroundHostTests {
    @Test func aCommandTypedAtThePromptIsReportedAndCtrlCClearsIt() throws {
        let host = try HostFixture.start(command: nil)
        defer { host.end() }
        let relay = try host.client()
        defer { relay.close() }
        relay.hello()
        let watcher = try host.control()
        defer { watcher.close() }
        #expect(watcher.foregrounds(until: nil) == [nil])

        relay.send(.input(Array("sleep 300\r".utf8)))
        #expect(watcher.foregrounds(until: "sleep") == [nil, "sleep"])

        relay.send(.input([0x03]))
        #expect(watcher.foregrounds(until: nil) == [nil, "sleep", nil])
    }

    /// Prompt hooks such as a git status run in the group of the login shell, also the one a resumed agent execs when it quits.
    @Test(arguments: [nil, #"exec -a -sh /bin/sh"#])
    func aProgramInTheGroupOfALoginShellIsNotReported(command: String?) throws {
        let host = try HostFixture.start(command: command)
        defer { host.end() }
        let relay = try host.client()
        defer { relay.close() }
        relay.hello()
        let watcher = try host.control()
        defer { watcher.close() }

        relay.send(.input(Array("x=$(sleep 2); echo \"done=$x=end\"\r".utf8)))

        #expect(relay.output(until: "done==end").contains("done==end"))
        #expect(watcher.foregrounds(until: "sleep", timeout: .milliseconds(200)) == [nil])
    }

    @Test func theProgramOfTheHostIsReportedUntilItExits() throws {
        let host = try HostFixture.start(command: "exec sleep 300")
        defer { host.end() }
        let watcher = try host.control()
        defer { watcher.close() }
        #expect(watcher.foregrounds(until: "sleep").last == "sleep")

        try kill(#require(host.record?.childPID), SIGTERM)

        #expect(watcher.foregrounds(until: nil).last == .some(nil))
    }

    /// A resumed agent runs in the group of `bash -c`, which only execs the login shell after the agent quits.
    @Test func aProgramInTheGroupOfAHostCommandIsReported() throws {
        let host = try HostFixture.start(command: "sleep 300; exec /bin/sh -l")
        defer { host.end() }
        let watcher = try host.control()
        defer { watcher.close() }

        #expect(watcher.foregrounds(until: "sleep").last == "sleep")
    }
}

extension SessionClient {
    /// Every foreground report so far, read until the last one names the expected program.
    func foregrounds(until expected: String?, timeout: Duration = .seconds(5)) -> [String?] {
        let names = { (frames: [SessionFrame]) -> [String?] in
            frames.compactMap { frame -> String?? in if case let .foreground(name) = frame { name } else { nil } }
        }
        return names(frames(timeout: timeout) { names($0).last == .some(expected) })
    }
}
