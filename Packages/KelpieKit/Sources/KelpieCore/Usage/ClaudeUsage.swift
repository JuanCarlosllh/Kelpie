import Foundation

/// The subscription limits of the Claude account that Claude Code is signed in with.
public struct ClaudeUsage: Codable, Sendable, Equatable {
    public var session: UsageWindow?
    public var week: UsageWindow?
    /// Weekly limits of single models, such as Opus, which count toward the week too.
    public var models: [ModelUsage]
    public var extra: ExtraUsage?
    public var plan: ClaudePlan?

    public init(session: UsageWindow?, week: UsageWindow?, models: [ModelUsage] = [], extra: ExtraUsage? = nil, plan: ClaudePlan? = nil) {
        self.session = session
        self.week = week
        self.models = models
        self.extra = extra
        self.plan = plan
    }
}

public struct UsageWindow: Codable, Sendable, Equatable {
    /// 0 is unused and 1 is the whole limit. It can pass 1 while extra usage pays for the rest.
    public var fraction: Double
    public var resetsAt: Date?

    public init(fraction: Double, resetsAt: Date?) {
        self.fraction = fraction
        self.resetsAt = resetsAt
    }

    public var percent: Int {
        Int((fraction * 100).rounded())
    }

    public var level: UsageLevel {
        UsageLevel(fraction: fraction)
    }
}

public struct ModelUsage: Codable, Sendable, Equatable {
    public var name: String
    public var window: UsageWindow

    public init(name: String, window: UsageWindow) {
        self.name = name
        self.window = window
    }
}

/// Pay-as-you-go credits that cover the time after a limit is reached, in the minor unit of their currency.
public struct ExtraUsage: Codable, Sendable, Equatable {
    public var used: Int
    public var limit: Int?
    public var currency: String
    public var exponent: Int

    public init(used: Int, limit: Int?, currency: String, exponent: Int) {
        self.used = used
        self.limit = limit
        self.currency = currency
        self.exponent = exponent
    }

    public var fraction: Double? {
        guard let limit, limit > 0 else { return nil }
        return Double(used) / Double(limit)
    }

    public func amount(_ minor: Int) -> Decimal {
        Decimal(sign: minor < 0 ? .minus : .plus, exponent: -exponent, significand: Decimal(abs(minor)))
    }
}

public struct ClaudePlan: Codable, Sendable, Equatable {
    public var subscription: String?
    public var tier: String?

    public init(subscription: String?, tier: String?) {
        self.subscription = subscription
        self.tier = tier
    }

    /// `team` with `default_claude_max_5x` reads Team · Max 5x.
    public var title: String? {
        switch (subscription.map(\.capitalized), tier.flatMap(Self.tierName)) {
        case let (plan?, tier?): tier.hasPrefix(plan) ? tier : "\(plan) · \(tier)"
        case let (plan, tier): plan ?? tier
        }
    }

    private static func tierName(_ tier: String) -> String? {
        guard let range = tier.range(of: #"(max|pro)(_\d+x)?$"#, options: .regularExpression) else { return nil }
        return tier[range].split(separator: "_").map(\.capitalized).joined(separator: " ").replacingOccurrences(of: "X", with: "x")
    }
}

public enum UsageLevel: String, Codable, Sendable {
    case normal
    case warning
    case critical

    public static let warningFraction = 0.75
    public static let criticalFraction = 0.9

    public init(fraction: Double) {
        self = fraction >= Self.criticalFraction ? .critical : fraction >= Self.warningFraction ? .warning : .normal
    }
}
