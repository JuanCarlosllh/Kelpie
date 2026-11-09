import Foundation
import KelpieCore

/// Kelpie's own reads of the Claude usage, kept for the history charts. Losing it only empties the charts.
@MainActor
public final class UsageHistoryFile: UsageHistoryStoring {
    public static let environmentKey = "KELPIE_USAGE_HISTORY"

    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> UsageHistoryFile {
        if let override = environment[environmentKey], !override.isEmpty {
            return UsageHistoryFile(url: URL(fileURLWithPath: override))
        }
        return UsageHistoryFile(url: URL(fileURLWithPath: "\(home)/Library/Application Support/Kelpie/usage-history-\(variant).json"))
    }

    public func load() -> UsageHistory {
        guard let data = try? Data(contentsOf: url) else { return UsageHistory() }
        do {
            return try JSONDecoder().decode(UsageHistory.self, from: data)
        } catch {
            Log.usage.error("usage history unreadable, starting a new one: \(String(describing: error), privacy: .public)")
            return UsageHistory()
        }
    }

    public func save(_ history: UsageHistory) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(history).write(to: url, options: .atomic)
        } catch {
            Log.usage.error("usage history not saved: \(String(describing: error), privacy: .public)")
        }
    }
}
