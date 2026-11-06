import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// The sheet is the user's consent to grant everything, so it must show what WebKit read, not what the manifest claims.
@MainActor
struct ExtensionSheetTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-sheet-\(UUID().uuidString)")

    private func review(in folder: URL? = nil) async throws -> ExtensionReview {
        let root = folder ?? root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let manifest = """
        {"manifest_version": 3, "name": "Sheet Probe", "version": "3.1", "permissions": ["storage", "offscreen", "tabs"],
         "optional_permissions": ["bookmarks"], "host_permissions": ["https://*.example.com/*"],
         "optional_host_permissions": ["https://optional.example/*"],
         "content_scripts": [{"matches": ["https://script.example/*"], "js": ["c.js"]}],
         "side_panel": {"default_path": "panel.html"}, "background": {"service_worker": "missing.js"}}
        """
        try Data(manifest.utf8).write(to: root.appending(path: "manifest.json"))
        try Data("1".utf8).write(to: root.appending(path: "c.js"))
        return try await ExtensionReview(WKWebExtension(resourceBaseURL: root))
    }

    @Test("Catches: a sheet that hides a site the install grants, lists an optional one, or keeps quiet about a dropped permission")
    func theReviewListsWhatTheInstallGrants() async throws {
        let review = try await review()
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(review.name == "Sheet Probe")
        #expect(review.version == "3.1")
        #expect(review.permissions == ["storage", "tabs"])
        #expect(review.sites == ["https://*.example.com/*", "https://script.example/*"])
        // WebKit on macOS 26 drops bookmarks and offscreen, and Kelpie has no side panel.
        #expect(review.unsupported == ["bookmarks", "offscreen", "side_panel"])
        #expect(!review.warnings.isEmpty)
    }

    @Test("Catches: a sheet whose text drops one of the lists the user consents to")
    func theSheetSaysEveryPart() async throws {
        let review = try await review()
        defer { try? FileManager.default.removeItem(at: root) }

        let alert = ExtensionSheet.alert(for: review)

        #expect(alert.messageText == "Install “Sheet Probe”?")
        #expect(alert.buttons.map(\.title) == ["Install", "Cancel"])
        for item in review.permissions + review.sites + review.unsupported + review.warnings {
            #expect(alert.informativeText.contains(item), "the sheet does not say \(item)")
        }
        #expect(alert.informativeText.contains("localhost included"))
    }

    @Test("Catches: state that reports a stopped extension as running, or leaves out what WebKit could not honour")
    func stateReportsEachExtension() async throws {
        let source = root.appending(path: "package")
        _ = try await review(in: source)
        let file = ExtensionFile(folder: root.appending(path: "extensions"))
        let host = ExtensionHost(file: file, configuration: .nonPersistent(), store: .nonPersistent())
        let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
        defer { try? FileManager.default.removeItem(at: root) }
        try await host.install(from: source, id: id, origin: .file(path: source.path))
        defer { host.controller.extensionContexts.forEach { try? host.controller.unload($0) } }

        let running = try #require(host.snapshots().first)
        try await host.setEnabled(id, false)
        let stopped = try #require(host.snapshots().first)

        #expect(running.loaded && running.enabled && running.source == source.path)
        #expect(running.unsupported == ["bookmarks", "offscreen", "side_panel"])
        #expect(!stopped.loaded && !stopped.enabled && stopped.unsupported.isEmpty)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(running)) as? [String: Any]
        #expect(Set(json?.keys.map(\.self) ?? []) == [
            "id", "name", "version", "source", "enabled", "loaded", "permissions", "sites", "unsupported", "errors",
        ])
    }
}

@MainActor
struct ExtensionStateAttackTests {
    @Test("Catches: a saved extension whose package no longer loads, reported as not loaded with no reason in state")
    func aFailedLoadSaysWhy() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-state-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "package")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data(#"{"manifest_version": 3, "name": "Broken", "version": "1.0"}"#.utf8).write(to: source.appending(path: "manifest.json"))
        let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
        let file = ExtensionFile(folder: root.appending(path: "extensions"))
        let package = try file.copyPackage(from: source, id: id, version: "1.0")
        try file.save(InstalledExtensions(extensions: [InstalledExtension(id: id, name: "Broken", version: "1.0", source: .file(path: source.path))]))
        try Data("not json".utf8).write(to: package.appending(path: "manifest.json"))
        let host = ExtensionHost(file: file, configuration: .nonPersistent(), store: .nonPersistent())

        await host.loadAll()

        let snapshot = try #require(host.snapshots().first)
        #expect(snapshot.enabled && !snapshot.loaded)
        #expect(!snapshot.errors.isEmpty, "state reports loaded=false with errors=\(snapshot.errors)")
    }

    @Test("Catches: a reason that carries the package path or WebKit's Swift type name instead of a sentence for the user")
    func theReasonNamesNeitherThePathNorTheType() async throws {
        let fixture = try BrokenFixture(count: 1)
        defer { fixture.remove() }
        let host = ExtensionHost(file: fixture.file, configuration: .nonPersistent(), store: .nonPersistent())

        await host.loadAll()

        let reason = try #require(host.snapshots().first?.errors.first)
        #expect(!reason.contains(fixture.root.path), "reason leaks the path: \(reason)")
        #expect(!reason.contains("WKNSError") && !reason.contains("Swift."), "reason names a type: \(reason)")
    }

    @Test("Catches: a failure recorded for one extension that shows on its healthy neighbour")
    func aFailureStaysWithItsExtension() async throws {
        let fixture = try BrokenFixture(count: 2)
        defer { fixture.remove() }
        let healthy = fixture.ids[1]
        let manifest = try #require(fixture.file.package(id: healthy, version: "1.0")).appending(path: "manifest.json")
        try Data(#"{"manifest_version": 3, "name": "Fine", "description": "Fine", "version": "1.0"}"#.utf8).write(to: manifest)
        let host = ExtensionHost(file: fixture.file, configuration: .nonPersistent(), store: .nonPersistent())

        await host.loadAll()

        let byID = Dictionary(uniqueKeysWithValues: host.snapshots().map { ($0.id, $0) })
        #expect(byID[fixture.ids[0]]?.loaded == false && byID[fixture.ids[0]]?.errors.isEmpty == false)
        #expect(byID[healthy]?.loaded == true && byID[healthy]?.errors.isEmpty == true, "healthy neighbour reports \(byID[healthy]?.errors ?? [])")
    }

    @Test("Catches: an install of a good package over an extension that failed to load that leaves the old reason in state")
    func aGoodInstallClearsTheOldReason() async throws {
        let fixture = try BrokenFixture(count: 1)
        defer { fixture.remove() }
        let host = ExtensionHost(file: fixture.file, configuration: .nonPersistent(), store: .nonPersistent())
        await host.loadAll()
        let good = try fixture.goodPackage(version: "2.0")

        try await host.install(from: good, id: fixture.ids[0], origin: .file(path: good.path))

        let snapshot = try #require(host.snapshots().first)
        #expect(snapshot.enabled && snapshot.loaded && snapshot.errors.isEmpty, "state reports \(snapshot.errors)")
    }

    @Test("Catches: a failed enable of a disabled extension that stays in state after the user disables it again")
    func aFailedEnableLeavesNothingAfterTheDisable() async throws {
        let fixture = try BrokenFixture(count: 1)
        defer { fixture.remove() }
        var list = fixture.file.load()
        list.extensions[0].enabled = false
        try fixture.file.save(list)
        let host = ExtensionHost(file: fixture.file, configuration: .nonPersistent(), store: .nonPersistent())
        await host.loadAll()

        await #expect(throws: (any Error).self) { try await host.setEnabled(fixture.ids[0], true) }
        try await host.setEnabled(fixture.ids[0], false)

        let snapshot = try #require(host.snapshots().first)
        #expect(!snapshot.enabled && snapshot.errors.isEmpty, "state reports \(snapshot.errors)")
    }
}

@MainActor
private struct BrokenFixture {
    let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-state-\(UUID().uuidString)")
    let file: ExtensionFile
    let ids: [String]

    init(count: Int) throws {
        file = ExtensionFile(folder: root.appending(path: "extensions"))
        let source = root.appending(path: "package")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data(#"{"manifest_version": 3, "name": "Broken", "version": "1.0"}"#.utf8).write(to: source.appending(path: "manifest.json"))
        var made: [String] = []
        var entries: [InstalledExtension] = []
        for _ in 0 ..< count {
            let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
            let package = try file.copyPackage(from: source, id: id, version: "1.0")
            try Data("not json".utf8).write(to: package.appending(path: "manifest.json"))
            entries.append(InstalledExtension(id: id, name: "Broken", version: "1.0", source: .file(path: source.path)))
            made.append(id)
        }
        ids = made
        try file.save(InstalledExtensions(extensions: entries))
    }

    func goodPackage(version: String) throws -> URL {
        let good = root.appending(path: "good-\(version)")
        try FileManager.default.createDirectory(at: good, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version": 3, "name": "Fine", "description": "Fine", "version": "\#(version)"}"#
        try Data(manifest.utf8).write(to: good.appending(path: "manifest.json"))
        return good
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
