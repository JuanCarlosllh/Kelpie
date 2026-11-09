import Foundation

public struct UsageSample: Codable, Sendable, Equatable {
    public var date: Date
    public var session: Double?
    public var week: Double?

    public init(date: Date, session: Double?, week: Double?) {
        self.date = date
        self.session = session
        self.week = week
    }
}

public struct UsagePoint: Sendable, Equatable {
    public var date: Date
    public var fraction: Double

    public init(date: Date, fraction: Double) {
        self.date = date
        self.fraction = fraction
    }
}

public struct UsageDay: Sendable, Equatable {
    public var start: Date
    /// Nil for a day of the window still to come.
    public var used: Double?

    public init(start: Date, used: Double?) {
        self.start = start
        self.used = used
    }
}

public struct UsageWeek: Sendable, Equatable {
    public var days: [UsageDay]
    /// What the first read of the window found already used, which no day can claim.
    public var before: Double

    public init(days: [UsageDay], before: Double) {
        self.days = days
        self.before = before
    }
}

/// The endpoint only tells the present, so Kelpie keeps its own reads to draw the past.
public struct UsageHistory: Codable, Sendable, Equatable {
    public static let kept: TimeInterval = 8 * 24 * 3600
    /// The popover reads again on open, which would crowd the poll's samples.
    public static let closest: TimeInterval = 240

    public private(set) var samples: [UsageSample]

    public init(samples: [UsageSample] = []) {
        self.samples = samples.sorted { $0.date < $1.date }
    }

    public mutating func record(_ usage: ClaudeUsage, at date: Date) {
        let sample = UsageSample(date: date, session: usage.session?.fraction, week: usage.week?.fraction)
        guard sample.session != nil || sample.week != nil else { return }
        if let last = samples.last, date.timeIntervalSince(last.date) < Self.closest {
            samples[samples.count - 1] = sample
        } else {
            samples.append(sample)
        }
        samples.removeAll { date.timeIntervalSince($0.date) > Self.kept }
    }

    /// The window starts empty, so the series opens at zero.
    public func sessionSeries(for window: UsageWindow) -> [UsagePoint] {
        guard let pace = UsagePace(window, period: .session, now: .distantFuture) else { return [] }
        let points = samples.filter { $0.date >= pace.start && $0.date <= pace.end }.compactMap { sample in
            sample.session.map { UsagePoint(date: sample.date, fraction: $0) }
        }
        return points.isEmpty ? [] : [UsagePoint(date: pace.start, fraction: 0)] + points
    }

    public func weekSeries(for window: UsageWindow, now: Date) -> UsageWeek? {
        guard let pace = UsagePace(window, period: .week, now: now) else { return nil }
        let day: TimeInterval = 24 * 3600
        var days = (0 ..< 7).map { index in
            let start = pace.start.addingTimeInterval(Double(index) * day)
            return UsageDay(start: start, used: start <= now ? 0 : nil)
        }
        let points = samples.filter { $0.date >= pace.start && $0.date <= pace.end }.compactMap { sample in
            sample.week.map { UsagePoint(date: sample.date, fraction: $0) }
        }
        guard let first = points.first else { return UsageWeek(days: days, before: 0) }
        var last = first.fraction
        for point in points.dropFirst() {
            let index = min(Int(point.date.timeIntervalSince(pace.start) / day), 6)
            days[index].used = (days[index].used ?? 0) + max(point.fraction - last, 0)
            last = point.fraction
        }
        return UsageWeek(days: days, before: first.fraction)
    }
}

@MainActor
public protocol UsageHistoryStoring: AnyObject {
    func load() -> UsageHistory
    func save(_ history: UsageHistory)
}
