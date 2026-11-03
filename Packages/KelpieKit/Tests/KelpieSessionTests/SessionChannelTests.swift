import Darwin
import Foundation
import KelpieCore
import KelpieSession
import Testing

@MainActor
final class Updates {
    var values: [SessionUpdate] = []

    /// The agent reports and losses, without the foreground reports that arrive at the pace of the host's scan.
    var agentUpdates: [SessionUpdate] {
        values.filter { if case .foreground = $0 { false } else { true } }
    }

    var lastState: AgentState? {
        if case let .agent(status)? = agentUpdates.last { status?.state } else { nil }
    }

    var foregrounds: [String?] {
        values.compactMap { update -> String?? in if case let .foreground(name) = update { name } else { nil } }
    }

    func wait(timeout: Duration = .seconds(5), until done: ([SessionUpdate]) -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while !done(values), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return done(values)
    }
}

@MainActor
struct SessionChannelTests {
    private func hosts(in folder: SessionFolder) throws -> SessionHosts {
        try SessionHosts(folder: folder.sessions, fallback: folder.root + "/fallback", executable: SessionExecutable.path)
    }

    private func watch(_ id: SessionID, with hosts: SessionHosts) -> Updates {
        let updates = Updates()
        hosts.watch(id) { updates.values.append($0) }
        return updates
    }

    @Test func aReportReachesTheApp() async throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)
        #expect(await updates.wait { _ in updates.agentUpdates == [.agent(nil)] })

        try host.report(.running, process: process)

        #expect(await updates.wait { _ in updates.lastState == .running })
        guard case let .agent(status)? = updates.agentUpdates.last else { return }
        #expect(status?.processID == process)
    }

    @Test func anAgentThatEndsWhileItsHostRunsIsReportedAsNone() async throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)
        try host.report(.running, process: process)
        #expect(await updates.wait { _ in updates.lastState == .running })

        kill(process, SIGKILL)

        #expect(await updates.wait { _ in updates.agentUpdates.last == .agent(nil) })
        #expect(host.isRunning)
    }

    /// The app keeps the resume point of a lost host's agent, so the end must not read as an agent that ended.
    @Test func theEndOfTheHostIsReportedOnceAsLost() async throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)
        try host.report(.done, process: process)
        #expect(await updates.wait { _ in updates.lastState == .done })
        let done = updates.agentUpdates.count

        kill(host.pid, SIGTERM)
        #expect(host.waitForExit(timeout: .seconds(5)))

        #expect(await updates.wait { $0.last == .lost })
        try? await Task.sleep(for: .milliseconds(500))
        #expect(Array(updates.agentUpdates.dropFirst(done)) == [.lost], "updates: \(updates.values)")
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

        #expect(await updates.wait { _ in updates.lastState == .waiting })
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
        #expect(await updates.wait { _ in updates.lastState == .running })
        firstRelay.close()
        kill(first.pid, SIGTERM)
        #expect(first.waitForExit(timeout: .seconds(5)))
        #expect(await updates.wait { $0.last == .lost })
        let lost = updates.values.count

        let second = try HostFixture.start(command: HostFixture.agentCommand, folder: folder, id: id)
        defer { second.end() }
        let (relay, process) = try second.agentProcess()
        defer { relay.close() }
        try second.report(.waiting, process: process)

        #expect(await updates.wait { _ in updates.lastState == .waiting })
        #expect(await updates.wait { $0.dropFirst(lost).contains(.foreground("sleep")) }, "updates: \(updates.values)")
    }

    @Test func aForegroundProgramReachesTheAppOnce() async throws {
        let host = try HostFixture.start(command: "exec sleep 300")
        defer { host.end() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)

        #expect(await updates.wait { _ in updates.foregrounds.last == "sleep" })
        try? await Task.sleep(for: .milliseconds(1500))
        #expect(updates.foregrounds.filter { $0 == "sleep" }.count == 1, "updates: \(updates.values)")
    }

    @Test func noUpdateArrivesAfterUnwatch() async throws {
        let host = try HostFixture.start(command: HostFixture.agentCommand)
        defer { host.end() }
        let (relay, process) = try host.agentProcess()
        defer { relay.close() }
        let hosts = try hosts(in: host.folder)
        let updates = watch(host.id, with: hosts)
        #expect(await updates.wait { _ in updates.agentUpdates == [.agent(nil)] && updates.foregrounds.last == "sleep" })
        let watched = updates.values

        hosts.unwatch(host.id)
        try host.report(.running, process: process)
        try? await Task.sleep(for: .milliseconds(300))

        #expect(updates.values == watched)
    }
}
