import AppKit
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// A list that fails to save on demand, so each host operation shows it changes nothing when the save fails.
@MainActor
final class FailingSaves: ExtensionStoring {
    nonisolated let real: ExtensionFile
    var fails = false

    init(folder: URL) {
        real = ExtensionFile(folder: folder)
    }

    func load() -> InstalledExtensions {
        real.load()
    }

    func save(_ installed: InstalledExtensions) throws(ExtensionStoreError) {
        if fails { throw .saveFailed }
        try real.save(installed)
    }

    func reconcile() -> InstalledExtensions {
        real.reconcile()
    }

    nonisolated func copyPackage(from source: URL, id: String, version: String) throws(ExtensionStoreError) -> URL {
        try real.copyPackage(from: source, id: id, version: version)
    }

    nonisolated func package(id: String, version: String) -> URL? {
        real.package(id: id, version: version)
    }

    nonisolated func removePackages(of id: String) {
        real.removePackages(of: id)
    }
}

extension ExtensionHostTests {
    private func failing(configuration: WKWebExtensionController.Configuration = .nonPersistent()) -> (FailingSaves, ExtensionHost) {
        let saves = FailingSaves(folder: root.appending(path: "failing"))
        let host = ExtensionHost(file: saves, configuration: configuration, store: Self.store)
        hosts.append(host)
        return (saves, host)
    }

    private func upgrade(to version: String) throws -> URL {
        let folder = root.appending(path: "upgrade-\(version)")
        try FileManager.default.copyItem(at: source, to: folder)
        let manifest = folder.appending(path: "manifest.json")
        let text = try String(contentsOf: manifest, encoding: .utf8).replacing(#""version": "1.0""#, with: #""version": "\#(version)""#)
        try Data(text.utf8).write(to: manifest)
        return folder
    }

    private func storedBytes(_ host: ExtensionHost) async -> Int {
        await host.controller.dataRecords(ofTypes: WKWebExtensionController.allExtensionDataTypes)
            .filter { $0.uniqueIdentifier == id }.reduce(0) { $0 + $1.totalSizeInBytes }
    }

    @Test("Catches: an upgrade whose list save fails unloads the working version, so the extension the list still shows as enabled stops in every tab")
    func aFailedUpgradeKeepsTheRunningVersion() async throws {
        let (saves, host) = failing()
        try await host.install(from: source, id: id, origin: .store)
        saves.fails = true

        await #expect(throws: ExtensionStoreError.saveFailed) {
            try await host.install(from: upgrade(to: "2.0"), id: id, origin: .store)
        }

        #expect(saves.real.load().extensions.map(\.version) == ["1.0"])
        #expect(host.controller.extensionContexts.map(\.uniqueIdentifier) == [id])
    }

    @Test("Catches: an enable whose load fails stays saved as enabled, so the list shows an extension on that is not running")
    func aFailedEnableLeavesTheListAsItWas() async throws {
        let (saves, host) = failing()
        try await host.install(from: source, id: id, origin: .store)
        try await host.setEnabled(id, false)
        saves.real.removePackages(of: id)

        await #expect(throws: ExtensionHostError.noPackage) { try await host.setEnabled(id, true) }

        #expect(saves.real.load().extensions.map(\.enabled) == [false])
        #expect(host.installed.extensions.map(\.enabled) == [false])
    }

    @Test("Catches: a remove whose list save fails has already unloaded the extension and wiped its storage, so a refused remove loses the user's data")
    func aFailedRemoveKeepsTheExtensionAndItsData() async throws {
        let (saves, host) = try failing(configuration: .init(identifier: UUID()))
        try await host.install(from: source, id: id, origin: .store)
        var stored = 0
        for _ in 0 ..< 750 where stored == 0 {
            stored = await storedBytes(host)
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(stored > 0)
        saves.fails = true

        await #expect(throws: ExtensionStoreError.saveFailed) { try await host.remove(id) }

        #expect(host.controller.extensionContexts.map(\.uniqueIdentifier) == [id])
        #expect(await storedBytes(host) > 0)
        #expect(saves.real.package(id: id, version: "1.0") != nil)
        saves.fails = false
        try await host.remove(id)
    }

    @Test("Catches: an enable that saves the list but never loads, so an extension the user turned back on does nothing")
    func anEnabledExtensionRunsAgain() async throws {
        let host = host()
        try await host.install(from: source, id: id, origin: .store)
        try await host.setEnabled(id, false)

        try await host.setEnabled(id, true)

        #expect(file.load().extensions.map(\.enabled) == [true])
        let content = open(in: host)
        #expect(await eventually { content.title == probed + "ran" })
    }

    @Test("Catches: a remove that wipes the stored data of every extension, not only its own")
    func aRemoveLeavesAnotherExtensionAndItsData() async throws {
        let host = host(configuration: .init(identifier: UUID()))
        let other = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
        try await host.install(from: source, id: id, origin: .store)
        try await host.install(from: source, id: other, origin: .store)
        let types = WKWebExtensionController.allExtensionDataTypes
        let bytes = { (owner: String) async in
            await host.controller.dataRecords(ofTypes: types).filter { $0.uniqueIdentifier == owner }.reduce(0) { $0 + $1.totalSizeInBytes }
        }
        var stored = 0
        for _ in 0 ..< 750 where stored == 0 {
            stored = await bytes(other)
            try await Task.sleep(for: .milliseconds(20))
        }

        try await host.remove(id)

        #expect(stored > 0)
        #expect(await bytes(other) == stored)
        #expect(host.controller.extensionContexts.map(\.uniqueIdentifier) == [other])
        try await host.remove(other)
    }
}

extension ExtensionHostTests {
    @Test("Catches: an enable that repeats on a running extension and fails to save unloads it, so the list says on while every tab lost its content script")
    func aFailedRepeatedEnableKeepsTheRunningExtension() async throws {
        let (saves, host) = failing()
        try await host.install(from: source, id: id, origin: .file(path: source.path))
        #expect(host.controller.extensionContexts.count == 1)
        saves.fails = true
        await #expect(throws: ExtensionStoreError.self) { try await host.setEnabled(id, true) }
        #expect(host.controller.extensionContexts.count == 1)
        #expect(saves.load().extensions.first?.enabled == true)
    }

    @Test("Catches: a disable whose save fails unloads first, so the list says on while the extension is stopped")
    func aFailedDisableKeepsTheExtensionRunning() async throws {
        let (saves, host) = failing()
        try await host.install(from: source, id: id, origin: .file(path: source.path))
        saves.fails = true
        await #expect(throws: ExtensionStoreError.self) { try await host.setEnabled(id, false) }
        #expect(host.controller.extensionContexts.count == 1)
        #expect(saves.load().extensions.first?.enabled == true)
    }

    @Test("Catches: an install whose save fails leaves a loaded extension that the list does not know, so it runs in tabs and is gone after a relaunch")
    func aFailedFirstInstallLeavesNothingRunning() async throws {
        let (saves, host) = failing()
        saves.fails = true
        await #expect(throws: ExtensionStoreError.self) { try await host.install(from: source, id: id, origin: .file(path: source.path)) }
        #expect(host.controller.extensionContexts.isEmpty)
        #expect(saves.load().extensions.isEmpty)
    }
}

extension ExtensionHostTests {
    @Test("Catches: an enable that loads and then fails to save leaves the extension running while the list says off, and it vanishes at the next launch")
    func aFailedEnableSaveUnloadsWhatItLoaded() async throws {
        let (saves, host) = failing()
        try await host.install(from: source, id: id, origin: .file(path: source.path))
        try await host.setEnabled(id, false)
        saves.fails = true

        await #expect(throws: ExtensionStoreError.self) { try await host.setEnabled(id, true) }

        #expect(host.controller.extensionContexts.isEmpty)
        #expect(saves.load().extensions.first?.enabled == false)
    }
}

extension ExtensionHostTests {
    @Test("Catches: an install over an existing id that keeps the old context or entry, so the new version never runs or a relaunch loads the old one")
    func anUpgradeRunsTheNewVersionAndKeepsOneEntry() async throws {
        let host = host()
        try await host.install(from: source, id: id, origin: .file(path: source.path))

        try await host.install(from: upgrade(to: "2.0"), id: id, origin: .store)

        #expect(file.load().extensions.map(\.version) == ["2.0"])
        #expect(host.controller.extensionContexts.map(\.webExtension.version) == ["2.0"])
        let relaunched = self.host()
        await relaunched.loadAll()
        #expect(relaunched.controller.extensionContexts.map(\.webExtension.version) == ["2.0"])
    }

    @Test("Catches: an install whose load fails after the save leaves the new entry in the list, so a relaunch shows an extension that never loaded")
    func aFailedFirstLoadTakesTheEntryBackOut() async throws {
        let host = host()
        let rogue = try await WKWebExtensionContext(for: WKWebExtension(resourceBaseURL: source))
        rogue.uniqueIdentifier = "rogue"
        rogue.baseURL = try #require(URL(string: "webkit-extension://\(id)/"))
        try host.controller.load(rogue)

        await #expect(throws: (any Error).self) { try await host.install(from: source, id: id, origin: .store) }

        #expect(file.load().extensions.isEmpty)
    }
}

extension ExtensionHostTests {
    private func hostWithCorruptedPackage() async throws -> ExtensionHost {
        let first = host()
        try await first.install(from: source, id: id, origin: .store)
        first.controller.extensionContexts.forEach { try? first.controller.unload($0) }
        let package = try #require(file.package(id: id, version: "1.0"))
        try Data("not json".utf8).write(to: package.appending(path: "manifest.json"))
        let second = host()
        await second.loadAll()
        return second
    }

    @Test("Catches: a load error that outlives a disable, so state shows an extension the user turned off as failing")
    func aDisabledExtensionReportsNoLoadError() async throws {
        let host = try await hostWithCorruptedPackage()
        #expect(try #require(host.snapshots().first).errors.isEmpty == false)

        try await host.setEnabled(id, false)

        let snapshot = try #require(host.snapshots().first)
        #expect(!snapshot.enabled)
        #expect(snapshot.errors.isEmpty, "a disabled extension reports \(snapshot.errors)")
    }

    @Test("Catches: a failed enable that leaves the launch error in state, so the reason shown is not the one that stopped it now")
    func aSecondFailureReplacesTheFirstReason() async throws {
        let host = try await hostWithCorruptedPackage()
        let first = try #require(host.snapshots().first).errors
        try await host.setEnabled(id, false)
        file.removePackages(of: id)

        await #expect(throws: ExtensionHostError.noPackage) { try await host.setEnabled(id, true) }

        let now = try #require(host.snapshots().first).errors
        #expect(now != first, "state still says \(now)")
    }

    @Test("Catches: a stale load error kept after a remove and a reinstall, so a running extension shows an error")
    func aReinstallAfterAFailedLoadReportsNoError() async throws {
        let host = try await hostWithCorruptedPackage()
        let launch = try #require(host.snapshots().first).errors
        try await host.remove(id)

        try await host.install(from: source, id: id, origin: .store)

        let snapshot = try #require(host.snapshots().first)
        #expect(snapshot.loaded)
        #expect(snapshot.errors.allSatisfy { !launch.contains($0) }, "still reports \(snapshot.errors)")
    }

    @Test("Catches: a failed launch load that a later enable does not clear, so a running extension keeps its old error")
    func anEnableAfterAFailedLoadClearsTheError() async throws {
        let host = try await hostWithCorruptedPackage()
        let launch = try #require(host.snapshots().first).errors
        try await host.setEnabled(id, false)
        let package = try #require(file.package(id: id, version: "1.0"))
        try? FileManager.default.removeItem(at: package)
        try FileManager.default.copyItem(at: source, to: package)

        try await host.setEnabled(id, true)

        let snapshot = try #require(host.snapshots().first)
        #expect(snapshot.loaded)
        #expect(snapshot.errors.allSatisfy { !launch.contains($0) }, "still reports \(snapshot.errors)")
    }

    @Test("Catches: a load reason that is the error's type name, so state says why only as WKNSError")
    func theReasonIsTheErrorsDescription() async throws {
        let host = try await hostWithCorruptedPackage()
        let package = try #require(file.package(id: id, version: "1.0"))
        let thrown = await #expect(throws: (any Error).self) { try await WKWebExtension(resourceBaseURL: package) }
        let expected = try #require(thrown).localizedDescription

        let reason = try #require(host.snapshots().first).errors
        #expect(reason == [expected], "state says \(reason)")
    }
}
