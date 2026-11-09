import Foundation
import KelpieCore

/// The usage endpoint is undocumented, so every part is optional and a missing one is left out rather than failing.
enum UsageReply {
    static func usage(from data: Data, plan: ClaudePlan?) throws(ClaudeUsageError) -> ClaudeUsage {
        let reply: Reply
        do {
            reply = try decoder.decode(Reply.self, from: data)
        } catch {
            throw .badReply
        }
        let limits = reply.limits ?? []
        return ClaudeUsage(
            session: reply.fiveHour?.window ?? limits.first { $0.kind == "session" }?.window,
            week: reply.sevenDay?.window ?? limits.first { $0.kind == "weekly_all" }?.window,
            models: models(reply, limits: limits),
            extra: reply.spend?.extra ?? reply.extraUsage?.extra,
            plan: plan,
        )
    }

    /// The list of limits names each scoped model. The older per-model fields fill in what it lacks.
    private static func models(_ reply: Reply, limits: [Limit]) -> [ModelUsage] {
        var models = limits.compactMap { limit -> ModelUsage? in
            guard limit.kind == "weekly_scoped", let name = limit.scope?.model?.displayName, let window = limit.window else { return nil }
            return ModelUsage(name: name, window: window)
        }
        for (name, field) in [("Opus", reply.sevenDayOpus), ("Sonnet", reply.sevenDaySonnet)] {
            guard let window = field?.window, !models.contains(where: { $0.name == name }) else { continue }
            models.append(ModelUsage(name: name, window: window))
        }
        return models
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    /// The reply carries microseconds, which the ISO 8601 parsers refuse, and a reset needs only the minute.
    private static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        return ISO8601DateFormatter().date(from: text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression))
    }

    private struct Reply: Decodable {
        let fiveHour: Period?
        let sevenDay: Period?
        let sevenDayOpus: Period?
        let sevenDaySonnet: Period?
        let limits: [Limit]?
        let spend: Spend?
        let extraUsage: Extra?
    }

    private struct Period: Decodable {
        let utilization: Double?
        let resetsAt: String?

        var window: UsageWindow? {
            utilization.map { UsageWindow(fraction: $0 / 100, resetsAt: UsageReply.date(resetsAt)) }
        }
    }

    private struct Limit: Decodable {
        let kind: String?
        let percent: Double?
        let resetsAt: String?
        let scope: Scope?

        var window: UsageWindow? {
            percent.map { UsageWindow(fraction: $0 / 100, resetsAt: UsageReply.date(resetsAt)) }
        }
    }

    private struct Scope: Decodable {
        let model: Model?
    }

    private struct Model: Decodable {
        let displayName: String?
    }

    private struct Spend: Decodable {
        let used: Money?
        let limit: Money?
        let enabled: Bool?

        var extra: ExtraUsage? {
            guard enabled == true, let used else { return nil }
            return ExtraUsage(used: used.amountMinor, limit: limit?.amountMinor, currency: used.currency, exponent: used.exponent)
        }
    }

    private struct Money: Decodable {
        let amountMinor: Int
        let currency: String
        let exponent: Int
    }

    private struct Extra: Decodable {
        let isEnabled: Bool?
        let monthlyLimit: Double?
        let usedCredits: Double?
        let currency: String?
        let decimalPlaces: Int?

        var extra: ExtraUsage? {
            guard isEnabled == true, let usedCredits else { return nil }
            return ExtraUsage(
                used: Int(usedCredits.rounded()), limit: monthlyLimit.map { Int($0.rounded()) }, currency: currency ?? "USD",
                exponent: decimalPlaces ?? 2,
            )
        }
    }
}
