import CryptoKit
import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// Installs through the request an agent sends, into a real controller and a real extension list.
@MainActor
final class ExtensionInstallTests {
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-install-\(UUID().uuidString)")
    private let file: ExtensionFile
    private let host: ExtensionHost

    init() throws {
        file = ExtensionFile(folder: root.appending(path: "extensions"))
        host = ExtensionHost(file: file, configuration: .nonPersistent(), store: Self.store)
    }

    isolated deinit {
        host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        try? FileManager.default.removeItem(at: root)
    }

    private func folder(_ name: String = "probe") throws -> URL {
        let folder = root.appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version": 3, "name": "Install Probe", "version": "1.0", "permissions": ["storage"]}"#
        try Data(manifest.utf8).write(to: folder.appending(path: "manifest.json"))
        return folder
    }

    private func zip(_ folder: URL) throws -> URL {
        let zip = root.appending(path: "\(folder.lastPathComponent).zip")
        let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", folder.path, zip.path])
        ditto.waitUntilExit()
        return zip
    }

    private func crx(_ folder: URL) throws -> URL {
        let header = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/crx3-header.bin")
        let crx = root.appending(path: "\(folder.lastPathComponent).crx")
        try (Data(contentsOf: header) + Data(contentsOf: zip(folder))).write(to: crx)
        return crx
    }

    private func request(_ arguments: [String: String]) throws -> ExtensionInstallRequest {
        try ExtensionInstallRequest(arguments: arguments)
    }

    private var packages: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: "extensions/packages").path)) ?? []
    }

    @Test("Catches: a ZIP or CRX installed under another id than its folder would get, or not loaded after the install", arguments: [
        "folder", "zip", "crx",
    ])
    func aPathInstallsAFolderZIPOrCRX(kind: String) async throws {
        let source = try folder()
        let path = switch kind {
        case "zip": try zip(source).path
        case "crx": try crx(source).path
        default: source.path
        }

        let entry = try await host.install(request(["path": path, "grant": "all"]))

        #expect(entry.id == ExtensionID.forFolder(at: path))
        #expect(entry.source == .file(path: path))
        #expect(file.load().extensions == [entry])
        #expect(host.isLoaded(entry.id))
    }

    @Test("Catches: an install without grant=all that copies the package or saves the list before it is refused")
    func anInstallWithoutGrantWritesNothing() throws {
        let source = try folder()

        let path = source.path
        #expect(throws: CommandError.self) { try ExtensionInstallRequest(arguments: ["path": path]) }

        #expect(file.load().extensions.isEmpty)
        #expect(packages.isEmpty)
    }

    @Test("Catches: two installs of one extension racing, so one copy replaces the other while WebKit loads it")
    func aSecondInstallOfOneIdFailsWhileTheFirstRuns() async throws {
        let install = try request(["path": folder().path, "grant": "all"])

        async let first = Result { try await host.install(install) }
        async let second = Result { try await host.install(install) }
        let results = await [first, second]

        #expect(results.count { if case .success = $0 { true } else { false } } == 1)
        #expect(results.count { if case let .failure(error) = $0 { error as? ExtensionHostError == .busy } else { false } } == 1)
    }

    @Test("Catches: an install that fails and keeps the id busy, so the extension can never be installed until a relaunch")
    func aFailedInstallReleasesItsId() async throws {
        let path = root.appending(path: "later").path
        let install = try request(["path": path, "grant": "all"])
        await #expect(throws: (any Error).self) { try await self.host.install(install) }

        _ = try folder("later")

        #expect(try await host.install(install).id == ExtensionID.forFolder(at: path))
    }

    @Test("Catches: a link inside a folder installed, so the extension reads a file outside its package")
    func aFolderWithALinkIsRefused() async throws {
        let source = try folder()
        try FileManager.default.createSymbolicLink(at: source.appending(path: "keys"), withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))

        await #expect(throws: ExtensionStoreError.holdsLink) { try await self.host.install(self.request(["path": source.path, "grant": "all"])) }

        #expect(file.load().extensions.isEmpty)
        #expect(packages.isEmpty)
    }
}

/// The store path end to end: a TLS update service, a package host and the CRX the store would send.
@MainActor
final class ExtensionStoreInstallTests {
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-store-install-\(UUID().uuidString)")
    private let file: ExtensionFile
    private let host: ExtensionHost

    init() throws {
        file = ExtensionFile(folder: root.appending(path: "extensions"))
        host = ExtensionHost(file: file, configuration: .nonPersistent(), store: Self.store)
    }

    isolated deinit {
        host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        try? FileManager.default.removeItem(at: root)
    }

    private func package() throws -> Data {
        let folder = root.appending(path: "probe")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"manifest_version": 3, "name": "Store Probe", "version": "2.0"}"#.utf8).write(to: folder.appending(path: "manifest.json"))
        let zip = root.appending(path: "probe.zip")
        let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", folder.path, zip.path])
        ditto.waitUntilExit()
        let header = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/crx3-header.bin")
        return try Data(contentsOf: header) + Data(contentsOf: zip)
    }

    private func serve(_ crx: Data, sha256: String? = nil, codebase: String? = nil) async throws -> LoopbackServer {
        let id = id
        let hash = sha256 ?? SHA256.hash(data: crx).map { String(format: "%02x", $0) }.joined()
        let server = try await LoopbackServer(identity: TestTLS.identity()) { base in
            let reply = """
            <gupdate xmlns="http://www.google.com/update2/response" protocol="2.0"><app appid="\(id)" status="ok">\
            <updatecheck codebase="\(codebase ?? base.appending(path: "p.crx").absoluteString)" size="\(crx.count)" \
            hash_sha256="\(hash)" status="ok" version="2.0"/></app></gupdate>
            """
            return [
                "/service": .init(headers: ["Content-Type": "text/xml"], body: reply),
                "/p.crx": .init(headers: ["Content-Type": "application/x-chrome-extension"], body: "", data: crx),
            ]
        }
        host.downloads = StoreDownloads(service: server.url("/service"), session: TestTLS.session, allows: { $0 == "127.0.0.1" })
        return server
    }

    @Test("Catches: a store install that skips the check, keeps the download in place, or lands under another id")
    func aStoreIdInstallsAfterTheCheck() async throws {
        let server = try await serve(package())
        defer { server.stop() }

        let entry = try await host.install(ExtensionInstallRequest(arguments: ["store": id, "grant": "all"]))

        #expect(entry.id == id)
        #expect(entry.source == .store)
        #expect(entry.version == "2.0")
        #expect(host.isLoaded(id))
        #expect(file.package(id: id, version: "2.0")?.lastPathComponent == "2.0.crx")
    }

    @Test("Catches: a package that fails a check installed anyway, or left half installed", arguments: ["hash", "codebase"])
    func aStorePackageThatFailsACheckLeavesNothing(failure: String) async throws {
        let server = try await failure == "hash"
            ? serve(package(), sha256: String(repeating: "0", count: 64))
            : serve(package(), codebase: "http://127.0.0.1:9/p.crx")
        defer { server.stop() }

        await #expect(throws: (any Error).self) { try await self.host.install(ExtensionInstallRequest(arguments: ["store": self.id, "grant": "all"])) }

        #expect(file.load().extensions.isEmpty)
        #expect(file.package(id: id, version: "2.0") == nil)
        #expect(!host.isLoaded(id))
    }

    @Test("Catches: Add to Kelpie installing a version its sheet never showed, because the store moved on while the sheet was open")
    func aStoreInstallOfAnotherVersionThanReviewedLeavesNothing() async throws {
        let server = try await serve(package())
        defer { server.stop() }

        await #expect(throws: ExtensionHostError.versionChanged) {
            try await self.host.install(ExtensionInstallRequest(arguments: ["store": self.id, "grant": "all", "version": "1.0"]))
        }

        #expect(file.load().extensions.isEmpty)
        #expect(file.package(id: id, version: "2.0") == nil)
        #expect(!host.isLoaded(id))
    }

    @Test("Catches: a staging folder left in the temporary folder when a package that passes the size and hash checks is not an extension")
    func theStagingFolderGoesWhenTheInstallFails() async throws {
        let server = try await serve(Data("not an extension".utf8))
        defer { server.stop() }

        await #expect(throws: (any Error).self) { try await self.host.install(ExtensionInstallRequest(arguments: ["store": self.id, "grant": "all"])) }

        let temporary = FileManager.default.temporaryDirectory
        let left = try FileManager.default.contentsOfDirectory(atPath: temporary.path).filter {
            FileManager.default.fileExists(atPath: temporary.appending(path: $0).appending(path: "\(id).crx").path)
        }
        #expect(left.isEmpty, "left \(left)")
        #expect(file.load().extensions.isEmpty)
    }
}
