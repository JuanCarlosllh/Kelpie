import CryptoKit
import Foundation

/// Packages and update replies as Chrome's update service sends them, for the tests that stand in for the store.
enum StoreFixtures {
    struct App {
        let id: String
        let version: String
        let codebase: String
        let package: Data
        var sha256: String?
        var size: Int?
    }

    /// A package as the store sends it: the CRX header from the fixtures, then a ZIP of the folder.
    static func crx(_ folder: URL) throws -> Data {
        let zip = folder.appendingPathExtension("zip")
        let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", folder.path, zip.path])
        ditto.waitUntilExit()
        defer { try? FileManager.default.removeItem(at: zip) }
        let header = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/crx3-header.bin")
        return try Data(contentsOf: header) + Data(contentsOf: zip)
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func reply(_ apps: [App]) -> String {
        let entries = apps.map { app in
            """
            <app appid="\(app.id)" status="ok"><updatecheck codebase="\(app.codebase)" size="\(app.size ?? app.package.count)" \
            hash_sha256="\(app.sha256 ?? sha256(app.package))" status="ok" version="\(app.version)"/></app>
            """
        }
        return #"<gupdate xmlns="http://www.google.com/update2/response" protocol="2.0">"# + entries.joined() + "</gupdate>"
    }
}
