import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

/// What the user does while an update runs, approvals with nothing waiting, and checks that fail.
extension ExtensionUpdateTests {
    @Test("Catches: an update that is downloading when the user removes or turns off the extension, and then installs it on again", arguments: [
        "remove", "disable",
    ])
    func anUpdateInFlightKeepsWhatTheUserDidMeanwhile(action: String) async throws {
        try await installFirst()
        let token = UUID().uuidString
        host.downloads = try HeldStore.downloads(token, id: id, version: "2.0", package: crx(folder("2.0", background: Self.second)))
        let running = Task { try await self.host.update(ExtensionUpdateRequest(arguments: [:])) }
        #expect(await eventually { HeldStore.isWaiting(token) })

        if action == "remove" { try await host.remove(id) } else { try await host.setEnabled(id, false) }
        HeldStore.release(token)
        _ = try? await running.value

        #expect(!host.isLoaded(id))
        if action == "remove" { #expect(entry == nil) } else { #expect(entry?.enabled == false) }
    }

    @Test("Catches: an update that turns on an extension the user turned off, or checks the store for it")
    func aTurnedOffExtensionIsNotChecked() async throws {
        try await installFirst()
        try await host.setEnabled(id, false)
        try await offer(crx(folder("2.0", background: Self.second)), as: "2.0")

        try await host.checkForUpdates(now: now)

        #expect(entry?.version == "1.0")
        #expect(entry?.enabled == false)
        #expect(!host.isLoaded(id))
        #expect(file.load().lastChecked == nil)
    }

    @Test("Catches: an approval of an extension with no waiting update that installs, turns on or fetches something")
    func anApprovalWithNothingWaitingChangesNothing() async throws {
        try await installFirst()
        try await host.setEnabled(id, false)

        await #expect(throws: ExtensionHostError.noUpdate) {
            try await self.host.update(ExtensionUpdateRequest(arguments: ["extension": self.id, "grant": "all"]))
        }
        await #expect(throws: ExtensionHostError.unknown) {
            try await self.host.update(ExtensionUpdateRequest(arguments: ["extension": String(repeating: "p", count: 32), "grant": "all"]))
        }

        #expect(entry?.enabled == false)
        #expect(!host.isLoaded(id))
        #expect(entry?.version == "1.0")
    }

    @Test("Catches: an approval that downloads again and installs what the store serves now, not the package whose added permissions were shown")
    func anApprovalInstallsTheWaitingPackageAfterARelaunch() async throws {
        try await installFirst()
        try await offer(crx(folder("2.0", change: ["permissions": ["storage", "tabs"]])), as: "2.0")
        try await host.update(ExtensionUpdateRequest(arguments: [:]))
        #expect(entry?.pendingUpdate == .init(version: "2.0", added: ["tabs"]))
        server?.stop()

        await host.loadAll()
        try await host.update(ExtensionUpdateRequest(arguments: ["extension": id, "grant": "all"]))

        #expect(entry?.version == "2.0")
        #expect(entry?.pendingUpdate == nil)
        #expect(entry?.permissions.contains("tabs") == true)
        #expect(host.isLoaded(id))
    }

    @Test("Catches: a store that fails or answers garbage counted as a check, so one network blip stops updates for a day", arguments: [
        ("500 Internal Server Error", ""), ("200 OK", "this is not an update reply"),
    ])
    func aFailedCheckIsTriedAgain(status: String, body: String) async throws {
        try await installFirst()
        let server = try await LoopbackServer(routes: ["/service": .init(status: status, body: body)], identity: TestTLS.identity())
        self.server = server
        host.downloads = StoreDownloads(service: server.url("/service"), session: TestTLS.session, allows: { $0 == "127.0.0.1" })

        await #expect(throws: (any Error).self) { try await self.host.checkForUpdates(now: self.now) }

        #expect(file.load().lastChecked == nil)
        #expect(entry?.version == "1.0")
    }

    @Test(
        "Catches: an update that is stopped by a remove still leaves its downloaded package on disk, or a waiting update installed over the removal",
        arguments: [
            "same grants", "more grants",
        ],
    )
    func aRemovedExtensionLeavesNoPackageBehind(kind: String) async throws {
        try await installFirst()
        let change: [String: Any] = kind == "more grants" ? ["permissions": ["storage", "tabs"]] : [:]
        let token = UUID().uuidString
        host.downloads = try HeldStore.downloads(token, id: id, version: "2.0", package: crx(folder("2.0", change: change)))
        let running = Task { try await self.host.update(ExtensionUpdateRequest(arguments: [:])) }
        #expect(await eventually { HeldStore.isWaiting(token) })

        try await host.remove(id)
        HeldStore.release(token)
        _ = try? await running.value

        #expect(entry == nil)
        #expect(!host.isLoaded(id))
        #expect(file.package(id: id, version: "2.0") == nil)
    }

    @Test("Catches: an approval that installs the waiting update over a remove made while it copies the package")
    func anApprovalInFlightKeepsARemove() async throws {
        try await installFirst()
        try await offer(crx(folder("2.0", change: ["permissions": ["storage", "tabs"]])), as: "2.0")
        try await host.update(ExtensionUpdateRequest(arguments: [:]))
        #expect(entry?.pendingUpdate != nil)

        let approving = Task { try await self.host.approveUpdate(self.id) }
        for _ in 0 ..< 100_000 where !host.installing.contains(id) {
            await Task.yield()
        }
        try #require(host.installing.contains(id))
        try await host.remove(id)
        await #expect(throws: ExtensionHostError.changed) { try await approving.value }

        #expect(entry == nil)
        #expect(!host.isLoaded(id))
    }

    @Test("Catches: an update refused because the user turned the extension off and on again while it downloaded")
    func anUnchangedEntryStillUpdates() async throws {
        try await installFirst()
        let token = UUID().uuidString
        host.downloads = try HeldStore.downloads(token, id: id, version: "2.0", package: crx(folder("2.0", background: Self.second)))
        let running = Task { try await self.host.update(ExtensionUpdateRequest(arguments: [:])) }
        #expect(await eventually { HeldStore.isWaiting(token) })

        try await host.setEnabled(id, false)
        try await host.setEnabled(id, true)
        HeldStore.release(token)
        try await running.value

        #expect(entry?.version == "2.0")
        #expect(host.isLoaded(id))
    }
}
