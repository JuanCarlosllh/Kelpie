import Foundation
import KelpieCore
@testable import KelpieUpdate

/// Answers requests to `*.test` hosts from a table, so a test serves releases, downloads and redirects without a network.
final class FakeGitHub: URLProtocol, @unchecked Sendable {
    private struct Reply {
        let status: Int
        let body: Data
        let location: URL?
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var replies: [String: Reply] = [:]

    static let api = URL(string: "https://api.test")!
    static let trusted: @Sendable (String) -> Bool = { $0 == "api.test" || $0 == "github.test" || $0 == "storage.test" }

    static func serve(_ url: URL, status: Int = 200, body: Data = Data(), redirect location: URL? = nil) {
        lock.withLock { replies[url.absoluteString] = Reply(status: status, body: body, location: location) }
    }

    static func releases(_ installation: UpdateInstallation) -> GitHubReleases {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeGitHub.self]
        return GitHubReleases(installation, api: api, session: URLSession(configuration: configuration), allows: trusted)
    }

    /// The URL GitHubReleases asks for the latest release of `repository`.
    static func latest(_ repository: String) -> URL {
        api.appending(path: "repos/\(repository)/releases/latest")
    }

    // swiftlint:disable:next static_over_final_class
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host()?.hasSuffix(".test") == true
    }

    // swiftlint:disable:next static_over_final_class
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else { return }
        let reply = Self.lock.withLock { Self.replies[url.absoluteString] } ?? Reply(status: 404, body: Data(), location: nil)
        let headers = reply.location.map { ["Location": $0.absoluteString] } ?? [:]
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: headers)!
        if let location = reply.location {
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: location), redirectResponse: response)
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
