import Foundation
import KelpieCore

@MainActor
public final class SettingsFile: SettingsStoring {
    public static let environmentKey = "KELPIE_SETTINGS"

    public let url: URL
    private var readOnly = false

    public init(url: URL) {
        self.url = url
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> SettingsFile {
        if let override = environment[environmentKey], !override.isEmpty {
            return SettingsFile(url: URL(fileURLWithPath: override))
        }
        return SettingsFile(url: URL(fileURLWithPath: "\(home)/Library/Application Support/Kelpie/settings-\(variant).json"))
    }

    public var ghosttyURL: URL {
        url.deletingPathExtension().appendingPathExtension("ghostty")
    }

    public func load() -> SettingValues {
        guard FileManager.default.fileExists(atPath: url.path) else { return SettingValues() }
        do {
            return try SettingValues(stored: JSONDecoder().decode([SettingKey: SettingValue].self, from: Data(contentsOf: url)))
        } catch {
            moveAside(after: error)
            return SettingValues()
        }
    }

    public func save(_ values: SettingValues) throws(SettingsStoreError) {
        guard !readOnly else { throw .readOnly }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoder.encode(values.stored).write(to: url, options: .atomic)
        } catch {
            let path = url.path
            Log.settings.error("settings not saved to \(path, privacy: .private): \(String(describing: error), privacy: .private)")
            throw .saveFailed
        }
    }

    private func moveAside(after error: any Error) {
        let aside = url.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            Log.settings.fault("unreadable settings moved to \(aside.path, privacy: .private): \(String(describing: error), privacy: .private)")
        } catch {
            readOnly = true
            Log.settings.fault("unreadable settings could not be moved, saving is off: \(String(describing: error), privacy: .private)")
        }
    }
}
