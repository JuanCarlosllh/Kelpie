import CryptoKit
import Foundation
import KelpieCore

/// The OAuth login Claude Code keeps in the login Keychain. Kelpie only reads it.
struct ClaudeLogin: Sendable, Equatable {
    static let service = "Claude Code-credentials"
    static let configVariable = "CLAUDE_CONFIG_DIR"

    let token: String
    let expiresAt: Date?
    let plan: ClaudePlan

    /// Claude Code names the item after its config folder, so each folder keeps its own login.
    static func service(environment: [String: String]) -> String {
        guard let folder = environment[configVariable], !folder.isEmpty else { return service }
        let digest = SHA256.hash(data: Data(folder.utf8)).map { String(format: "%02x", $0) }.joined()
        return "\(service)-\(digest.prefix(8))"
    }

    static func parse(_ data: Data) throws(ClaudeUsageError) -> ClaudeLogin {
        guard let stored = try? JSONDecoder().decode(Stored.self, from: data), let oauth = stored.claudeAiOauth, !oauth.accessToken.isEmpty else {
            throw .notSignedIn
        }
        return ClaudeLogin(
            token: oauth.accessToken,
            expiresAt: oauth.expiresAt.map { Date(timeIntervalSince1970: $0 / 1000) },
            plan: ClaudePlan(subscription: oauth.subscriptionType, tier: oauth.rateLimitTier),
        )
    }

    func isExpired(at now: Date) -> Bool {
        expiresAt.map { $0 <= now } ?? false
    }

    private struct Stored: Decodable {
        let claudeAiOauth: OAuth?
    }

    private struct OAuth: Decodable {
        let accessToken: String
        let expiresAt: Double?
        let subscriptionType: String?
        let rateLimitTier: String?
    }
}
