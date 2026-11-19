import Foundation

/// How full the orchestrator's context is, read from the usage of its last reply.
public struct ContextUsage: Equatable, Sendable {
    public static let standardWindow = 200_000
    public static let extendedWindow = 1_000_000

    /// Nil once a compaction ended the context that the last reply measured, until the next reply.
    public let tokens: Int?
    /// The most the context held in the read, which tells a 1M window apart after a compaction.
    public let peak: Int
    public let window: Int

    public init(tokens: Int?, peak: Int, launchOptions: [String] = []) {
        self.tokens = tokens
        self.peak = max(peak, tokens ?? 0)
        let extended = launchOptions.contains { $0.contains("[1m]") } || self.peak > Self.standardWindow
        window = extended ? Self.extendedWindow : Self.standardWindow
    }

    public func launched(with options: [String]) -> ContextUsage {
        ContextUsage(tokens: tokens, peak: peak, launchOptions: options)
    }

    public var isCompacted: Bool {
        tokens == nil
    }

    public var fraction: Double {
        min(Double(tokens ?? 0) / Double(window), 1)
    }

    public var level: UsageLevel {
        UsageLevel(fraction: fraction)
    }
}
