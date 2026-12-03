import CryptoKit
import Foundation
import KelpieCore

/// A tiny ad-hoc signed app, zipped the way the release workflow zips Kelpie.
enum FakeApp {
    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "kelpie-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func make(in folder: URL, id: String = "dev.kelpie.Kelpie", version: String = "0.2.0", signed: Bool = true) throws -> URL {
        let app = folder.appending(path: "Kelpie.app")
        let macOS = app.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let info: [String: Any] = [
            "CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleExecutable": "Kelpie", "CFBundlePackageType": "APPL",
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Contents/Info.plist"))
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: macOS.appending(path: "Kelpie"))
        if signed { try run("/usr/bin/codesign", ["--force", "--sign", "-", app.path]) }
        return app
    }

    static func zip(_ app: URL) throws -> Data {
        let zip = app.deletingLastPathComponent().appending(path: "release.zip")
        try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, zip.path])
        return try Data(contentsOf: zip)
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
    }
}
