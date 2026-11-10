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
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(Contents(workers: workers)).write(to: url, options: .atomic)
        } catch {
            Log.orchestrator.error("workers not saved: \(String(describing: error), privacy: .public)")
        }
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
