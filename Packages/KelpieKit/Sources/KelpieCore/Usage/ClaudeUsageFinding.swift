/// Reads the usage of the Claude account Claude Code is signed in with. It never refreshes that login.
public protocol ClaudeUsageFinding: Sendable {
    func usage() async throws(ClaudeUsageError) -> ClaudeUsage
}

public enum ClaudeUsageError: Error, Equatable, Sendable, CustomStringConvertible {
    case notSignedIn
    case expired
    case unauthorized
    case rateLimited(retryAfter: Duration?)
    case unreachable
    case badReply

    public var description: String {
        switch self {
        case .notSignedIn: "Sign in to Claude Code to see your usage."
        case .expired: "The Claude Code login has expired. Start Claude Code to renew it."
        case .unauthorized: "Claude did not accept the login. Run /login in Claude Code."
        case .rateLimited: "Claude asked to wait before the next check."
        case .unreachable: "Claude could not be reached."
        case .badReply: "Claude answered in an unexpected way."
        }
    }

    public var retryAfter: Duration? {
        guard case let .rateLimited(retryAfter) = self else { return nil }
        return retryAfter
    }

    /// Kelpie reads the login itself, so these clear as soon as Claude Code renews it.
    public var isLogin: Bool {
        switch self {
        case .notSignedIn, .expired, .unauthorized: true
        default: false
        }
    }
}
