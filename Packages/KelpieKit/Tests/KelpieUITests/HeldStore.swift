import CryptoKit
import Foundation
@testable import KelpieUI

/// A store on a custom URL protocol that holds the package until a test lets it go, so a test can act while an update downloads.
final class HeldStore: URLProtocol, @unchecked Sendable {
    private struct Entry {
        var reply: String
        var package: Data
        var waiting: HeldStore?
        var released = false
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var entries: [String: Entry] = [:]

    static func downloads(_ token: String, id: String, version: String, package: Data) -> StoreDownloads {
        let hash = SHA256.hash(data: package).map { String(format: "%02x", $0) }.joined()
        let reply = """
        <gupdate xmlns="http://www.google.com/update2/response" protocol="2.0"><app appid="\(id)" status="ok">\
        <updatecheck codebase="https://127.0.0.1/held/\(token)/p.crx" size="\(package.count)" \
        hash_sha256="\(hash)" status="ok" version="\(version)"/></app></gupdate>
        """
        lock.withLock { entries[token] = Entry(reply: reply, package: package) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HeldStore.self]
        return StoreDownloads(
            service: URL(string: "https://127.0.0.1/held/\(token)/service")!, session: URLSession(configuration: configuration),
            allows: { $0 == "127.0.0.1" },
        )
    }

    static func isWaiting(_ token: String) -> Bool {
        lock.withLock { entries[token]?.waiting != nil }
    }

    static func release(_ token: String) {
        let waiter: HeldStore? = lock.withLock {
            entries[token]?.released = true
            defer { entries[token]?.waiting = nil }
            return entries[token]?.waiting
        }
        waiter?.finish()
    }

    // swiftlint:disable:next static_over_final_class
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.path.hasPrefix("/held/") == true
    }

    // swiftlint:disable:next static_over_final_class
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let parts = request.url?.pathComponents, parts.count == 4 else { return }
        let token = parts[2]
        if parts[3] == "service" {
            respond(Data(Self.lock.withLock { Self.entries[token]?.reply ?? "" }.utf8), type: "text/xml")
            return
        }
        let released = Self.lock.withLock {
            if Self.entries[token]?.released != true { Self.entries[token]?.waiting = self }
            return Self.entries[token]?.released == true
        }
        if released { finish() }
    }

    override func stopLoading() {}

    private func finish() {
        guard let token = request.url?.pathComponents[2], let package = Self.lock.withLock({ Self.entries[token]?.package }) else { return }
        respond(package, type: "application/x-chrome-extension")
    }

    private func respond(_ data: Data, type: String) {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
