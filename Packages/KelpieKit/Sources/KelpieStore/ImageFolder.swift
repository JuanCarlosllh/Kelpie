import Foundation
import KelpieCore

/// Images the user pastes into a conversation, where Claude Code reads them. Each save drops those older than 30 days.
public struct ImageFolder: ImageSaving {
    public static let environmentKey = "KELPIE_CONVERSATION_IMAGES"
    static let lifetime: TimeInterval = 30 * 24 * 3600

    public let path: String

    public init(path: String) {
        self.path = path
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> ImageFolder {
        if let override = environment[environmentKey], !override.isEmpty { return ImageFolder(path: override) }
        return ImageFolder(path: "\(home)/Library/Application Support/Kelpie/conversation-images-\(variant)")
    }

    public func save(_ data: Data, fileExtension: String) throws -> String {
        let folder = URL(fileURLWithPath: path)
        let file = folder.appending(path: "\(UUID().uuidString).\(fileExtension)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        prune(before: Date().addingTimeInterval(-Self.lifetime))
        try data.write(to: file, options: .atomic)
        return file.path
    }

    private func prune(before cutoff: Date) {
        let files = (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path), includingPropertiesForKeys: [.contentModificationDateKey])) ??
            []
        for file in files {
            guard let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, modified < cutoff else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }
}
