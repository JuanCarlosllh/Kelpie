import Foundation

/// How full the orchestrator's context is, read from the usage of its last reply.
public struct ContextUsage: Equatable, Sendable {
    public static let standardWindow = 200_000
    public static let extendedWindow = 1_000_000
    public static let historyLimit = 240
    /// The models before Opus 4.6 and Sonnet 4.6, which hold 1M tokens only when launched with `[1m]`.
    static let standardModels = [
        "claude-3", "claude-opus-4-2", "claude-sonnet-4-2", "claude-opus-4-1", "claude-opus-4-5", "claude-sonnet-4-5", "claude-haiku-4-5",
    ]

    /// Nil once a compaction ended the context that the last reply measured, until the next reply.
    public let parts: ContextParts?
    /// The most the context held in the read, which tells a 1M window apart after a compaction.
    public let peak: Int
    public let window: Int
    public let model: String?
    public let lastCompaction: Compaction?
    public let history: [ContextSample]

    public init(
        parts: ContextParts?, peak: Int, model: String? = nil, lastCompaction: Compaction? = nil, history: [ContextSample] = [],
        launchOptions: [String] = [],
    ) {
        self.parts = parts
        self.peak = max(peak, parts?.total ?? 0)
        self.model = model
        self.lastCompaction = lastCompaction
        self.history = history
        let extended = launchOptions.contains { $0.contains("[1m]") } || self.peak > Self.standardWindow || Self.holdsMillion(model)
        window = extended ? Self.extendedWindow : Self.standardWindow
    }

    static func holdsMillion(_ model: String?) -> Bool {
        guard let model, model.hasPrefix("claude-") else { return false }
        return !standardModels.contains { model.hasPrefix($0) }
    }

    public func launched(with options: [String]) -> ContextUsage {
        ContextUsage(parts: parts, peak: peak, model: model, lastCompaction: lastCompaction, history: history, launchOptions: options)
    }

    public var tokens: Int? {
        parts?.total
    }

    public var free: Int? {
        tokens.map { max(window - $0, 0) }
    }

    public var isCompacted: Bool {
        parts == nil
    }

    public var fraction: Double {
        min(Double(tokens ?? 0) / Double(window), 1)
    }

    public var level: UsageLevel {
        UsageLevel(fraction: fraction)
    }
}

/// The last reply's request and output, which together are what the next request starts from.
public struct ContextParts: Equatable, Sendable {
    public let cached: Int
    public let new: Int
    public let output: Int

    public init(cached: Int = 0, new: Int = 0, output: Int = 0) {
        self.cached = cached
        self.new = new
        self.output = output
    }

    public var total: Int {
        cached + new + output
    }
}

/// The context after one reply. A compaction starts a new run, so a chart does not join the drop.
public struct ContextSample: Equatable, Sendable {
    public let tokens: Int
    public let run: Int

    public init(tokens: Int, run: Int) {
        self.tokens = tokens
        self.run = run
    }
}

public struct Compaction: Equatable, Sendable {
    public let date: Date?
    public let tokensBefore: Int?
    public let isAutomatic: Bool

    public init(date: Date?, tokensBefore: Int?, isAutomatic: Bool) {
        self.date = date
        self.tokensBefore = tokensBefore
        self.isAutomatic = isAutomatic
    }
}

public extension Conversation {
    private static let usageMarker = Data(#""usage""#.utf8)
    private static let boundaryMarker = Data(#""compact_boundary""#.utf8)

    /// Nil until the main agent replied or compacted. Only lines that may carry either are decoded.
    static func context(from lines: [Data]) -> ContextUsage? {
        var parts: ContextParts?
        var peak = 0
        var model: String?
        var compaction: Compaction?
        var history: [ContextSample] = []
        var lastReply: String?
        var compactions = 0
        var isKnown = false
        for data in lines where data.range(of: usageMarker) != nil || data.range(of: boundaryMarker) != nil {
            guard let line = try? JSONDecoder().decode(ContextLine.self, from: data), line.isSidechain != true else { continue }
            if line.isCompactBoundary {
                parts = nil
                peak = max(peak, line.compactMetadata?.preTokens ?? 0)
                compaction = line.compaction
                compactions += 1
                lastReply = nil
                isKnown = true
            } else if line.type == "assistant", let message = line.message, message.model != "<synthetic>", let usage = message.usage {
                parts = usage.parts
                peak = max(peak, usage.parts.total)
                model = message.model ?? model
                let sample = ContextSample(tokens: usage.parts.total, run: compactions)
                if message.id != nil, message.id == lastReply { history[history.count - 1] = sample } else { history.append(sample) }
                lastReply = message.id
                isKnown = true
            }
        }
        let recent = Array(history.suffix(ContextUsage.historyLimit))
        return isKnown ? ContextUsage(parts: parts, peak: peak, model: model, lastCompaction: compaction, history: recent) : nil
    }
}

private struct ContextLine: Decodable {
    let type: String?
    let subtype: String?
    let isSidechain: Bool?
    let timestamp: String?
    let message: Message?
    let compactMetadata: CompactMetadata?

    var isCompactBoundary: Bool {
        type == "system" && subtype == "compact_boundary"
    }

    var compaction: Compaction {
        Compaction(
            date: timestamp.flatMap { try? Date($0, strategy: .iso8601) },
            tokensBefore: compactMetadata?.preTokens,
            isAutomatic: compactMetadata?.trigger == "auto",
        )
    }

    struct Message: Decodable {
        let id: String?
        let model: String?
        let usage: ReplyUsage?
    }

    struct CompactMetadata: Decodable {
        let trigger: String?
        let preTokens: Int?
    }
}

/// Everything the request sent plus what the reply added, which is what the next request starts from.
private struct ReplyUsage: Decodable {
    let inputTokens: Int?
    let cacheCreationInputTokens: Int?
    let cacheReadInputTokens: Int?
    let outputTokens: Int?

    var parts: ContextParts {
        ContextParts(
            cached: cacheReadInputTokens ?? 0, new: (inputTokens ?? 0) + (cacheCreationInputTokens ?? 0), output: outputTokens ?? 0,
        )
    }

    private enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
        case outputTokens = "output_tokens"
    }
}
