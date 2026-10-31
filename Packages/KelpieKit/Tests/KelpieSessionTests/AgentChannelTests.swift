import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

@MainActor
final class Updates {
    var values: [AgentStatus?] = []

    func wait(timeout: Duration = .seconds(5), until done: ([AgentStatus?]) -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while !done(values), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return done(values)
    }
}

@MainActor
struct AgentChannelTests {
    private func hosts(in folder: SessionFolder) throws -> SessionHosts {
        try SessionHosts(folder: folder.sessions, fallback: folder.root + "/fallback", executable: SessionExecutable.path)
    }

    private func watch(_ id: SessionID, with hosts: SessionHosts) -> Updates {
        let updates = Updates()
        hosts.watchAgent(of: id) { updates.values.append($0) }
        return updates
    }

    @Test func aReportReachesTheApp() async throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)
        #expect(await updates.wait { $0 == [nil] })

        try host.report(.running, process: process)

        #expect(await updates.wait { $0.last??.state == .running })
        #expect(updates.values.last??.processID == process)
    }

    @Test func theEndOfTheHostClearsTheAgentOnce() async throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)
        try host.report(.done, process: process)
        #expect(await updates.wait { $0.last??.state == .done })

        kill(host.pid, SIGTERM)
        #expect(host.waitForExit(timeout: .seconds(5)))

        #expect(await updates.wait { $0.last == .some(nil) })
        try? await Task.sleep(for: .milliseconds(500))
        let afterDone = updates.values.split { $0?.state == .done }.last.map(Array.init)
        #expect(afterDone == [nil], "updates: \(updates.values)")
        host.end()
    }

    /// The relay of a new tab starts its host only after the app opened the tab.
    @Test func aWatchThatStartsBeforeTheHostFollowsIt() async throws {
        let folder = SessionFolder()
        let id = SessionID.random()
        let hosts = try hosts(in: folder)
        let updates = watch(id, with: hosts)
        try? await Task.sleep(for: .milliseconds(300))

        let host = try HostFixture.start(command: HostFixture.agentCommand, folder: folder, id: id)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        try host.report(.waiting, process: process)

        #expect(await updates.wait { $0.last??.state == .waiting })
    }

    /// A lost session comes back under the same ID when its relay starts a new host.
    @Test func aHostThatComesBackIsFollowedAgain() async throws {
        let folder = SessionFolder()
        let id = SessionID.random()
        let first = try HostFixture.start(command: HostFixture.agentCommand, folder: folder, id: id)
        let hosts = try hosts(in: folder)
        let updates = watch(id, with: hosts)
        let (firstRelay, firstProcess) = try first.agentProcess()
        try first.report(.running, process: firstProcess)
        #expect(await updates.wait { $0.last??.state == .running })
        firstRelay.close()
        kill(first.pid, SIGTERM)
        #expect(first.waitForExit(timeout: .seconds(5)))
        #expect(await updates.wait { $0.last == .some(nil) })

        let second = try HostFixture.start(command: HostFixture.agentCommand, folder: folder, id: id)
        defer { second.end() }
        let (relay, process) = try second.agentProcess()
        defer { relay.close() }
        try second.report(.waiting, process: process)

        #expect(await updates.wait { $0.last??.state == .waiting })
    }

    @Test func noUpdateArrivesAfterUnwatch() async throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)
        #expect(await updates.wait { $0 == [nil] })

        hosts.unwatchAgent(of: host.id)
        try host.report(.running, process: process)
        try? await Task.sleep(for: .milliseconds(300))

        #expect(updates.values == [nil])
    }
}
