import Foundation
import KelpieCore
@testable import KelpieUsage
import Testing

struct UsageReplyTests {
    /// Trimmed from a real reply, with the unused code-named fields left in as null.
    static let reply = Data("""
    {
     "five_hour": {"utilization": 52.0, "resets_at": "2026-11-09T13:00:00.423068+00:00", "limit_dollars": null},
     "seven_day": {"utilization": 9.0, "resets_at": "2026-11-14T10:00:00.423086+00:00"},
     "seven_day_oauth_apps": null, "seven_day_opus": null, "seven_day_sonnet": null, "tangelo": null,
     "extra_usage": {"is_enabled": true, "monthly_limit": 500000, "used_credits": 2611.0, "utilization": 0.5222, "currency": "EUR",
                     "decimal_places": 2},
     "limits": [
      {"kind": "session", "group": "session", "percent": 52, "severity": "normal", "resets_at": "2026-11-09T13:00:00.423068+00:00",
       "scope": null, "is_active": true},
      {"kind": "weekly_all", "group": "weekly", "percent": 9, "resets_at": "2026-11-14T10:00:00.423086+00:00", "scope": null},
      {"kind": "weekly_scoped", "group": "weekly", "percent": 0, "resets_at": "2026-11-14T10:00:00+00:00",
       "scope": {"model": {"id": null, "display_name": "Fable"}, "surface": null}}
     ],
     "spend": {"used": {"amount_minor": 2611, "currency": "EUR", "exponent": 2},
               "limit": {"amount_minor": 500000, "currency": "EUR", "exponent": 2}, "percent": 1, "enabled": true}
    }
    """.utf8)

    @Test func readsBothWindowsWithTheirResets() throws {
        let usage = try UsageReply.usage(from: Self.reply, plan: nil)
        #expect(usage.session?.percent == 52)
        #expect(usage.week?.percent == 9)
        let reset = try #require(usage.session?.resetsAt)
        #expect(reset.timeIntervalSince1970.rounded(.down) == 1_794_229_200)
    }

    @Test func readsScopedModelsAndSpend() throws {
        let usage = try UsageReply.usage(from: Self.reply, plan: ClaudePlan(subscription: "team", tier: nil))
        #expect(usage.models == [ModelUsage(name: "Fable", window: UsageWindow(fraction: 0, resetsAt: usage.models.first?.window.resetsAt))])
        #expect(usage.extra == ExtraUsage(used: 2611, limit: 500_000, currency: "EUR", exponent: 2))
        #expect(usage.plan?.subscription == "team")
    }

    @Test func fallsBackToTheOlderFields() throws {
        let older = Data("""
        {"five_hour": {"utilization": 80, "resets_at": null}, "seven_day": null,
         "seven_day_opus": {"utilization": 30, "resets_at": "2026-11-14T10:00:00+00:00"},
         "extra_usage": {"is_enabled": true, "monthly_limit": null, "used_credits": 150, "currency": "USD", "decimal_places": 2}}
        """.utf8)
        let usage = try UsageReply.usage(from: older, plan: nil)
        #expect(usage.session == UsageWindow(fraction: 0.8, resetsAt: nil))
        #expect(usage.week == nil)
        #expect(usage.models.map(\.name) == ["Opus"])
        #expect(usage.extra == ExtraUsage(used: 150, limit: nil, currency: "USD", exponent: 2))
    }

    @Test func disabledExtraUsageIsLeftOut() throws {
        let reply = Data(#"{"five_hour": null, "spend": {"used": {"amount_minor": 0, "currency": "EUR", "exponent": 2}, "enabled": false}}"#.utf8)
        let usage = try UsageReply.usage(from: reply, plan: nil)
        #expect(usage.extra == nil && usage.session == nil && usage.models.isEmpty)
    }

    @Test func garbageIsABadReply() {
        #expect(throws: ClaudeUsageError.badReply) { try UsageReply.usage(from: Data("<html>".utf8), plan: nil) }
    }
}

struct ClaudeUsageAPIWireTests {
    @Test func theRequestCarriesTheTokenAndTheBetaHeader() {
        let request = ClaudeUsageAPI.request(token: "secret")
        #expect(request.url?.absoluteString == "https://api.anthropic.com/api/oauth/usage")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "oauth-2025-04-20")
    }

    @Test(arguments: [(200, nil), (401, ClaudeUsageError.unauthorized), (403, .unauthorized), (500, .unreachable)] as [(Int, ClaudeUsageError?)])
    func statusesMapToErrors(status: Int, expected: ClaudeUsageError?) throws {
        let response = try #require(HTTPURLResponse(url: ClaudeUsageAPI.endpoint, statusCode: status, httpVersion: nil, headerFields: nil))
        #expect(Result { () throws(ClaudeUsageError) in try ClaudeUsageAPI.check(response) }.error == expected)
    }

    @Test func aRateLimitCarriesItsWait() throws {
        let response = try #require(HTTPURLResponse(
            url: ClaudeUsageAPI.endpoint, statusCode: 429, httpVersion: nil, headerFields: ["Retry-After": "120"],
        ))
        #expect(throws: ClaudeUsageError.rateLimited(retryAfter: .seconds(120))) { try ClaudeUsageAPI.check(response) }
        #expect(ClaudeUsageAPI.retryAfter("Wed, 21 Oct 2026 07:28:00 GMT") == nil)
    }
}

private extension Result {
    var error: Failure? {
        guard case let .failure(error) = self else { return nil }
        return error
    }
}
