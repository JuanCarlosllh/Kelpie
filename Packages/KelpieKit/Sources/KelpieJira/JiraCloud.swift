import Foundation
import KelpieCore

public final class JiraCloud: JiraIssueFinding, Sendable {
    /// Bounds a reply that trickles in, which the per-request timeout alone never ends.
    public static let transferLimit: TimeInterval = 60

    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = JiraRequest.timeout
        configuration.timeoutIntervalForResource = Self.transferLimit
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration, delegate: RedirectGuard(), delegateQueue: nil)
    }

    public func issues(for keys: [JiraIssueKey], with credentials: JiraCredentials) async throws(JiraError) -> [JiraIssueKey: JiraIssue] {
        var merged: [JiraIssueKey: JiraIssue] = [:]
        for chunk in JiraRequest.chunks(keys) {
            let (data, response) = try await send(JiraRequest.bulkFetch(chunk, with: credentials))
            try JiraReply.check(response)
            try merged.merge(JiraReply.issues(from: data, asked: chunk)) { first, _ in first }
        }
        return merged
    }

    public func icon(at url: URL, with credentials: JiraCredentials) async throws(JiraError) -> Data {
        let request = try JiraRequest.icon(at: url, with: credentials)
        let (data, response) = try await send(request)
        return try JiraReply.icon(from: data, response: response)
    }

    private func send(_ request: URLRequest) async throws(JiraError) -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw JiraError.invalidReply }
            if !(200 ..< 300).contains(http.statusCode) {
                Log.jira.error("Jira answered with status \(http.statusCode, privacy: .public)")
            }
            return (data, http)
        } catch let error as JiraError {
            throw error
        } catch let error as URLError {
            Log.jira.error("request failed, URL error code \(error.code.rawValue, privacy: .public)")
            throw error.code == .timedOut ? .timedOut : .unreachable
        } catch {
            Log.jira.error("request failed")
            throw .unreachable
        }
    }
}

private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    /// The Authorization header follows a redirect, so only the same https origin may receive it.
    static func allow(_ request: URLRequest, from task: URLSessionTask) -> URLRequest? {
        guard let original = task.originalRequest?.url, let target = request.url,
              target.scheme?.lowercased() == "https",
              original.host(percentEncoded: false)?.lowercased() == target.host(percentEncoded: false)?.lowercased(),
              original.port == target.port
        else {
            Log.jira.error("refused a redirect to another origin")
            return nil
        }
        return request
    }

    func urlSession(
        _: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest request: URLRequest,
    ) async -> URLRequest? {
        Self.allow(request, from: task)
    }
}
