import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

/// Updates of several extensions at once, a waiting update with a page and a popup open, and an install that fails half way.
extension ExtensionUpdateTests {
    @Test("Catches: an update check that asks the store once per extension, or replaces an extension the store has nothing newer for")
    func oneCheckAsksForEveryStoreExtension() async throws {
        try await installFirst()
        let other = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
        try await host.install(from: folder("1.0"), id: other, origin: .store)
        try await offer([id: ("2.0", crx(folder("2.0", background: Self.second))), other: ("1.0", crx(folder("1.0")))])

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "2.0")
        #expect(file.load().extensions.first { $0.id == other }?.version == "1.0")
        let checks = server?.requests.filter { $0.hasPrefix("/service") } ?? []
        #expect(checks.count == 1 && checks.allSatisfy { $0.contains(id) && $0.contains(other) }, "checks \(checks)")
        #expect(server?.requests.contains { $0.hasPrefix("/\(other)") } == false)
    }

    @Test("Catches: an update that waits for approval but leaves the old package's page or popup on screen")
    func aWaitingUpdateClosesThePageAndThePopup() async throws {
        try await installFirst()
        let page = try open(host.optionsPage(of: id).absoluteString)
        let tab = try open("about:blank")
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        try host.performAction(id, in: tab)
        #expect(await eventually { self.host.popup?.snapshot != nil })
        try await offer(crx(folder("2.0", change: ["permissions": ["storage", "tabs"]])), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.pendingUpdate != nil)
        #expect(commands.filter { $0.0 == CommandDescriptor.closeTerminal.id }.map(\.1) == [["terminal": String(page.rawValue), "force": "true"]])
        #expect(await eventually { self.host.popup?.snapshot == nil })
        #expect(restored.isEmpty)
    }

    @Test("Catches: an update whose install fails after the pages closed that leaves them closed, or stops the version that works")
    func aFailedInstallOpensThePagesAgain() async throws {
        try await installFirst()
        let options = try host.optionsPage(of: id).absoluteString
        let page = try open(options)
        let place = try #require(workspace.place(of: page))
        let packages = try #require(file.package(id: id, version: "1.0")).deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: packages.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: packages.path) }
        try await offer(crx(folder("2.0", background: Self.second)), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "1.0")
        #expect(host.isLoaded(id))
        #expect(restored == [ClosedPage(location: options, place: place)])
    }

    @Test("Catches: an update that fails for one store extension and stops the check, so the next extension is never updated")
    func aFailedUpdateDoesNotStopTheNextOne() async throws {
        try await installFirst()
        let other = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
        try await host.install(from: folder("1.0"), id: other, origin: .store)
        let packages = try #require(file.package(id: id, version: "1.0")).deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: packages.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: packages.path) }
        try await offer([id: ("2.0", crx(folder("2.0"))), other: ("2.0", crx(folder("2.0", background: Self.second)))])

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "1.0")
        #expect(file.load().extensions.first { $0.id == other }?.version == "2.0")
    }

    @Test("Catches: an update whose package says another version than the store reply that closes the pages of the working version")
    func aPackageWithAnotherVersionLeavesThePagesOpen() async throws {
        try await installFirst()
        try open(host.optionsPage(of: id).absoluteString)
        try await offer([id: ("2.0", crx(folder("3.0")))])

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "1.0")
        #expect(commands.filter { $0.0 == CommandDescriptor.closeTerminal.id }.isEmpty)
        #expect(restored.isEmpty)
    }

    @Test("Catches: an install of a store package whose host patterns WebKit lists but cannot grant again, which leaves the list without a running extension")
    func hostPatternsOfEveryShapeInstallAndRun() async throws {
        let sites = ["*://*/*", "https://*.example.com/path/*", "http://localhost:3000/*", "file:///*", "*://*.co.uk/*"]
        try await host.install(from: folder("1.0", change: ["host_permissions": sites]), id: id, origin: .store)

        #expect(host.isLoaded(id))
        #expect(entry?.sites.isEmpty == false)
    }
}
