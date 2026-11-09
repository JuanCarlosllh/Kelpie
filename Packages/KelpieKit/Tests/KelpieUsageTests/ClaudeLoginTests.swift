import Foundation
import KelpieCore
@testable import KelpieUsage
import Testing

struct ClaudeLoginTests {
    @Test func theDefaultFolderUsesThePlainService() {
        #expect(ClaudeLogin.service(environment: [:]) == "Claude Code-credentials")
        #expect(ClaudeLogin.service(environment: ["CLAUDE_CONFIG_DIR": ""]) == "Claude Code-credentials")
    }

    @Test func aConfigFolderAddsTheStartOfItsHash() {
        let service = ClaudeLogin.service(environment: ["CLAUDE_CONFIG_DIR": "/Users/me/.claude-clean"])
        #expect(service == "Claude Code-credentials-671ace86")
    }

    @Test func readsTheTokenExpiryAndPlan() throws {
        let stored = Data("""
        {"claudeAiOauth": {"accessToken": "token", "refreshToken": "refresh", "expiresAt": 1794255759040,
         "subscriptionType": "team", "rateLimitTier": "default_claude_max_5x"}, "mcpOAuth": {}}
        """.utf8)
        let login = try ClaudeLogin.parse(stored)
        #expect(login.token == "token")
        #expect(login.plan.title == "Team · Max 5x")
        #expect(login.isExpired(at: Date(timeIntervalSince1970: 1_794_255_760)))
        #expect(!login.isExpired(at: Date(timeIntervalSince1970: 1_794_255_758)))
    }

    @Test(arguments: ["", "{}", #"{"claudeAiOauth": {"accessToken": ""}}"#, "not json"])
    func anythingElseIsNotSignedIn(text: String) {
        #expect(throws: ClaudeUsageError.notSignedIn) { try ClaudeLogin.parse(Data(text.utf8)) }
    }
}
