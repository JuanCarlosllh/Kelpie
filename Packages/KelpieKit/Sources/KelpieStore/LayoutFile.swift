import Foundation
import KelpieCore

@MainActor
public final class LayoutFile: LayoutStoring {
    public static let environmentKey = "KELPIE_LAYOUT"

    public let url: URL
    private var readOnly = false

    private struct VersionOnly: Decodable {
        let version: Int
    }

    public init(url: URL) {
        self.url = url
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> LayoutFile {
        if let override = environment[environmentKey], !override.isEmpty {
            return LayoutFile(url: URL(fileURLWithPath: override))
        }
        return LayoutFile(url: URL(fileURLWithPath: "\(home)/Library/Application Support/Kelpie/layout-\(variant).json"))
    }

    public func load() -> SavedLayout? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            let version = try JSONDecoder().decode(VersionOnly.self, from: data).version
            if version > SavedLayout.currentVersion {
                return keepNewer(data, version: version)
            }
            return try JSONDecoder().decode(SavedLayout.self, from: data)
        } catch {
            moveAside(after: error)
            return nil
        }
    }

    public func save(_ layout: SavedLayout) throws(LayoutStoreError) {
        guard !readOnly else { throw .readOnly }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            try encoder.encode(layout).write(to: url, options: .atomic)
        } catch {
            let path = url.path
            Log.layout.error("layout not saved to \(path, privacy: .private): \(String(describing: error), privacy: .private)")
            throw .saveFailed
        }
    }

    private func keepNewer(_ data: Data, version: Int) -> SavedLayout? {
        readOnly = true
        let path = url.path
        Log.layout.fault("layout file at \(path, privacy: .private) has version \(version), newer than \(SavedLayout.currentVersion), saving is off")
        return try? JSONDecoder().decode(SavedLayout.self, from: data)
    }

    private func moveAside(after error: any Error) {
        let aside = url.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            Log.layout.fault("unreadable layout moved to \(aside.path, privacy: .private): \(String(describing: error), privacy: .private)")
        } catch {
            readOnly = true
            Log.layout.fault("unreadable layout could not be moved, saving is off: \(String(describing: error), privacy: .private)")
        }
    }
}
