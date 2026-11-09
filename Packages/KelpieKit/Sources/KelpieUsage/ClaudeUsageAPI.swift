import Foundation
import KelpieCore

/// Asks Anthropic for the limits of the account Claude Code is signed in with, using the token Claude Code keeps.
/// It never refreshes that token, because a refresh replaces the refresh token and would sign Claude Code out.
public final class ClaudeUsageAPI: ClaudeUsageFinding {
    static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    static let timeout: TimeInterval = 15

    private let environment: @Sendable () async -> [String: String]
    private let session: URLSession

    /// The environment is the login environment of the terminals, which holds the CLAUDE_CONFIG_DIR that Claude Code sees.
    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Self.timeout
        configuration.timeoutIntervalForResource = Self.timeout * 2
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    public func usage() async throws(ClaudeUsageError) -> ClaudeUsage {
        let service = await ClaudeLogin.service(environment: environment())
        let login = try await ClaudeLogin.parse(SecurityTool.password(service: service, account: NSUserName()))
        guard !login.isExpired(at: .now) else { throw .expired }
        let (data, response) = try await send(Self.request(token: login.token))
        try Self.check(response)
        return try UsageReply.usage(from: data, plan: login.plan)
    }

    static func request(token: String) -> URLRequest {
        var request = URLRequest(url: endpoint, timeoutInterval: timeout)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Kelpie", forHTTPHeaderField: "User-Agent")
        return request
    }

    static func check(_ response: HTTPURLResponse) throws(ClaudeUsageError) {
        switch response.statusCode {
        case 200 ..< 300: return
        case 401, 403: throw .unauthorized
        case 429: throw .rateLimited(retryAfter: retryAfter(response.value(forHTTPHeaderField: "Retry-After")))
        default: throw .unreachable
        }
    }

    static func retryAfter(_ header: String?) -> Duration? {
        guard let header, let seconds = Int(header.trimmingCharacters(in: .whitespaces)), seconds > 0 else { return nil }
        return .seconds(seconds)
    }

    private func send(_ request: URLRequest) async throws(ClaudeUsageError) -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ClaudeUsageError.badReply }
            if !(200 ..< 300).contains(http.statusCode) {
                Log.usage.error("usage answered with status \(http.statusCode, privacy: .public)")
            }
            return (data, http)
        } catch let error as ClaudeUsageError {
            throw error
        } catch let error as URLError {
            Log.usage.error("usage request failed, URL error code \(error.code.rawValue, privacy: .public)")
            throw .unreachable
        } catch {
            throw .unreachable
        }
    }
}

/// The token must reach only the endpoint itself.
private final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest) async -> URLRequest? {
        Log.usage.error("refused a redirect of the usage request")
        return nil
    }
}
