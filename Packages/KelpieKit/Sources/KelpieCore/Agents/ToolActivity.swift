import Foundation

/// When each terminal's agent started its recent tools, for the sparkline of a board card.
public struct ToolActivity: Equatable, Sendable {
    public static let kept: TimeInterval = 300

    private var starts: [TerminalID: [Date]] = [:]

    public init() {}

    public mutating func note(_ start: Date, for id: TerminalID) {
        var list = starts[id, default: []].filter { start.timeIntervalSince($0) < Self.kept }
        guard list.last != start else { return }
        list.append(start)
        starts[id] = list
    }

    public mutating func forget(_ id: TerminalID) {
        starts[id] = nil
    }

    /// Tool starts per bucket, the oldest bucket first and the last one ending now.
    public func buckets(of id: TerminalID, now: Date, count: Int = 16, width: TimeInterval = 15) -> [Int] {
        var buckets = Array(repeating: 0, count: count)
        for start in starts[id] ?? [] {
            let age = now.timeIntervalSince(start)
            guard age >= 0 else { continue }
            let back = Int(age / width)
            if back < count { buckets[count - 1 - back] += 1 }
        }
        return buckets
    }
}
