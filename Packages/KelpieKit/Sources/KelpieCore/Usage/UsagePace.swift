import Foundation

public enum UsagePeriod: Sendable {
    case session
    case week

    public var length: TimeInterval {
        switch self {
        case .session: 5 * 3600
        case .week: 7 * 24 * 3600
        }
    }
}

public enum UsageForecast: Sendable, Equatable {
    case reached
    case full(when: Date)
    case ends(near: Double)
}

/// How far into its window a limit is, compared with how much of it is used.
public struct UsagePace: Sendable, Equatable {
    public static let earliestElapsed = 0.1
    public static let smallestFraction = 0.01

    public let start: Date
    public let end: Date
    /// 0 at the start of the window and 1 at its reset.
    public let elapsed: Double
    public let fraction: Double

    public init?(_ window: UsageWindow, period: UsagePeriod, now: Date) {
        guard let end = window.resetsAt else { return nil }
        self.end = end
        start = end.addingTimeInterval(-period.length)
        elapsed = min(max(now.timeIntervalSince(start) / period.length, 0), 1)
        fraction = window.fraction
    }

    /// Early in a window a few minutes of work would forecast nonsense, so there is none.
    public var forecast: UsageForecast? {
        if fraction >= 1 { return .reached }
        guard elapsed >= Self.earliestElapsed, fraction >= Self.smallestFraction else { return nil }
        let projected = fraction / elapsed
        guard projected >= 1 else { return .ends(near: projected) }
        return .full(when: start.addingTimeInterval(end.timeIntervalSince(start) / projected))
    }
}
