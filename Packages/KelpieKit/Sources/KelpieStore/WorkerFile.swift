import Foundation
import KelpieCore

@MainActor
public final class WorkerFile: WorkerStoring {
    public static let environmentKey = "KELPIE_WORKERS"

    public let url: URL

    private struct Contents: Codable {
        var version = 1
        var workers: [OwnedWorker]
    }

    private struct ActivityContents: Codable {
        var version = 1
        var entries: [ActivityEntry]
    }

    /// Next to the workers file, so each checkout and variant keeps its own.
    public var activityURL: URL {
        url.deletingPathExtension().appendingPathExtension("activity.json")
    }

    public init(url: URL) {
        self.url = url
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> WorkerFile {
        if let override = environment[environmentKey], !override.isEmpty {
            return WorkerFile(url: URL(fileURLWithPath: override))
        }
        return WorkerFile(url: URL(fileURLWithPath: "\(home)/Library/Application Support/Kelpie/workers-\(variant).json"))
    }

    public func load() -> [OwnedWorker] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        do {
            return try Self.decoder.decode(Contents.self, from: data).workers
        } catch {
            Log.orchestrator.fault("workers file unreadable, the orchestrator owns no workers: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    public func save(_ workers: [OwnedWorker]) {
        do {
            try write(Contents(workers: workers), to: url)
        } catch {
            Log.orchestrator.error("workers not saved: \(String(describing: error), privacy: .public)")
        }
    }

    public func loadActivity() -> [ActivityEntry] {
        guard let data = try? Data(contentsOf: activityURL) else { return [] }
        return (try? Self.decoder.decode(ActivityContents.self, from: data).entries) ?? []
    }

    public func saveActivity(_ entries: [ActivityEntry]) {
        do {
            try write(ActivityContents(entries: entries), to: activityURL)
        } catch {
            Log.orchestrator.error("orchestrator activity not saved: \(String(describing: error), privacy: .public)")
        }
    }

    private func write(_ value: some Encodable, to target: URL) throws {
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(value).write(to: target, options: .atomic)
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
