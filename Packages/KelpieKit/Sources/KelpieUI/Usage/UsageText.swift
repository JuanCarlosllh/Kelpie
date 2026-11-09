import Foundation
import KelpieCore
import SwiftUI

enum UsageText {
    /// Within a day the countdown matters most. Further away, the weekday and time say more.
    static func reset(_ date: Date, now: Date = .now, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let left = date.timeIntervalSince(now)
        guard left > 0 else { return "Resets now" }
        var time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        time.timeZone = timeZone
        guard left < 24 * 3600 else {
            var weekday = Date.FormatStyle(locale: locale).weekday(.wide)
            weekday.timeZone = timeZone
            return "Resets \(date.formatted(weekday)) at \(date.formatted(time))"
        }
        let rounded = Duration.seconds(max(60, (left / 60).rounded(.up) * 60))
        let countdown = rounded.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated, zeroValueUnits: .hide).locale(locale))
        return "Resets in \(countdown), at \(date.formatted(time))"
    }

    static func tokens(_ count: Int, locale: Locale = .current) -> String {
        count.formatted(.number.notation(.compactName).precision(.significantDigits(2)).locale(locale))
    }

    static func percent(_ window: UsageWindow?) -> String {
        window.map { "\($0.percent)%" } ?? "–"
    }

    static func money(_ minor: Int, of extra: ExtraUsage, locale: Locale = .current) -> String {
        extra.amount(minor).formatted(.currency(code: extra.currency).locale(locale))
    }

    static func extra(_ extra: ExtraUsage, locale: Locale = .current) -> String {
        let used = money(extra.used, of: extra, locale: locale)
        guard let limit = extra.limit else { return "\(used) used" }
        return "\(used) of \(money(limit, of: extra, locale: locale))"
    }

    static func summary(_ usage: ClaudeUsage?) -> String {
        guard let usage else { return "Claude usage" }
        return "Claude usage: \(percent(usage.session)) of the 5 hour limit, \(percent(usage.week)) of the weekly limit"
    }
}

extension UsageLevel {
    var tint: Color {
        switch self {
        case .normal: .accentColor
        case .warning: .orange
        case .critical: .red
        }
    }
}
