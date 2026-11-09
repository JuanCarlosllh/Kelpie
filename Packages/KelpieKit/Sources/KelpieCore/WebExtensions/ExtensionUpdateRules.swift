import Foundation

/// When the daily update asks the store, and which answer counts as newer.
public enum ExtensionUpdateRules {
    public static let interval: TimeInterval = 24 * 60 * 60

    /// A clock set back would stop the checks for good, so a last check in the future counts as due.
    public static func isDue(lastChecked: Date?, now: Date) -> Bool {
        lastChecked.map { now.timeIntervalSince($0) >= interval || now < $0 } ?? true
    }

    /// Chrome compares versions number by number, and a missing number counts as 0.
    public static func isNewer(_ version: String, than installed: String) -> Bool {
        let new = numbers(version)
        let old = numbers(installed)
        for index in 0 ..< max(new.count, old.count) {
            let lhs = index < new.count ? new[index] : 0
            let rhs = index < old.count ? old[index] : 0
            if lhs != rhs { return lhs > rhs }
        }
        return false
    }

    private static func numbers(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 }
    }
}
