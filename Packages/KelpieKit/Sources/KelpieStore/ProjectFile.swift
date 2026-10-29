import Foundation
import KelpieCore

@MainActor
public final class ProjectFile: ProjectStoring {
    public static let environmentKey = "KELPIE_PROJECTS"

    public let url: URL
    private var readOnly = false

    public init(url: URL) {
        self.url = url
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> ProjectFile {
        if let override = environment[environmentKey], !override.isEmpty {
            return ProjectFile(url: URL(fileURLWithPath: override))
        }
        return ProjectFile(url: URL(fileURLWithPath: "\(home)/Library/Application Support/Kelpie/projects-\(variant).json"))
    }

    public func load() -> SavedWorkspace {
        guard FileManager.default.fileExists(atPath: url.path) else { return SavedWorkspace() }
        do {
            return try JSONDecoder().decode(SavedWorkspace.self, from: Data(contentsOf: url))
        } catch {
            moveAside(after: error)
            return SavedWorkspace()
        }
    }

    public func save(_ saved: SavedWorkspace) throws(ProjectStoreError) {
        guard !readOnly else { throw .readOnly }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            try encoder.encode(saved).write(to: url, options: .atomic)
        } catch {
            let path = url.path
            Log.projects.error("project list not saved to \(path, privacy: .private): \(String(describing: error), privacy: .private)")
            throw .saveFailed
        }
    }

    private func moveAside(after error: any Error) {
        let aside = url.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            Log.projects.fault("unreadable project list moved to \(aside.path, privacy: .private): \(String(describing: error), privacy: .private)")
        } catch {
            readOnly = true
            Log.projects.fault("unreadable project list could not be moved, saving is off: \(String(describing: error), privacy: .private)")
        }
    }
}
