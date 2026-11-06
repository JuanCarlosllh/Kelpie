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
    @Test(
        "Catches: a saved extension whose package no longer loads, reported as not loaded with no reason in state",
        .disabled("story 208-a6ed: loadAll only logs a load failure"),
    )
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
}
