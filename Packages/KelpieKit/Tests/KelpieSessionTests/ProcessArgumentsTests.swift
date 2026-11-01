import Darwin
import Foundation
@testable import KelpieSession
import Testing

/// Resume repeats the flags the user started the agent with, and only the agent process still holds them.
struct ProcessArgumentsTests {
    private func spawn(_ arguments: [String], environment: [String]) throws -> pid_t {
        let argv = arguments.map { strdup($0) } + [nil]
        let envp = environment.map { strdup($0) } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        try #require(posix_spawn(&pid, arguments[0], nil, nil, argv, envp) == 0)
        return pid
    }

    private func reap(_ pid: pid_t) {
        kill(pid, SIGKILL)
        var status: Int32 = 0
        waitpid(pid, &status, 0)
    }

    /// macOS hides the environment of its own platform binaries, so the process here is the built helper, as Claude is a third-party binary.
    @Test func theArgumentsAndTheEnvironmentOfALiveProcessAreRead() throws {
        let host = try HostFixture.start(command: "exec sleep 300", environment: ["MARK": "kelpie one"])
        defer { host.end() }

        let read = try #require(ProcessArguments.of(host.pid))

        #expect(read.arguments == [SessionExecutable.path, "host", host.folder.sessions, host.id.rawValue, "80", "24", "exec sleep 300"])
        #expect(read.environment["MARK"] == "kelpie one")
        #expect(read.environment["SHELL"] == "/bin/sh")
    }

    @Test func aProcessThatIsGoneGivesNothing() throws {
        let pid = try spawn(["/bin/sleep", "30"], environment: [])
        reap(pid)

        #expect(ProcessArguments.of(pid) == nil)
    }
}
