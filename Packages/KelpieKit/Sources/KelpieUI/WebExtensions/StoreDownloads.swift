import CryptoKit
import Foundation
import KelpieCore

enum StoreDownloadError: Error, Equatable, CustomStringConvertible {
    case serviceFailed
    case notInStore
    case unavailable(String)
    case untrustedHost
    case tooLarge
    case downloadFailed
    case sizeMismatch
    case hashMismatch

    var description: String {
        switch self {
        case .serviceFailed: "the Chrome Web Store did not answer the update check"
        case .notInStore: "the Chrome Web Store has no package for that extension"
        case let .unavailable(status): "the Chrome Web Store refused the extension: \(status)"
        case .untrustedHost: "the Chrome Web Store named a download host Kelpie does not trust"
        case .tooLarge: "the extension is larger than 64 MiB"
        case .downloadFailed: "the extension package could not be downloaded"
        case .sizeMismatch: "the downloaded package does not have the size the store gave"
        case .hashMismatch: "the downloaded package does not have the SHA-256 the store gave"
        }
    }
}

/// Fetches a store extension as Chrome's updater does: one update check, then the package it names, kept only when its size and
/// SHA-256 match the check. TLS and that hash are the integrity, because Kelpie checks no CRX signature.
struct StoreDownloads: Sendable {
    static let limit = 64 << 20
    static let googleHosts: @Sendable (String) -> Bool = { $0 == "clients2.google.com" || $0.hasSuffix(".googleusercontent.com") }
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 60
        return URLSession(configuration: configuration)
    }()

    var service = ChromeWebStore.updateService
    var session = StoreDownloads.session
    var allows = StoreDownloads.googleHosts

    /// One request for every extension, as Chrome's updater sends it, answered per id.
    func checks(for extensions: [(id: String, version: String)]) async throws -> [String: UpdateCheck] {
        let (reply, response) = try await session.data(from: ChromeWebStore.updateCheckURL(for: extensions, service: service))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw StoreDownloadError.serviceFailed }
        return try ChromeWebStore.updateChecks(in: reply)
    }

    /// Writes `<id>.crx` into `folder`, which should be new and empty, and returns it.
    func fetch(_ id: String, into folder: URL) async throws -> URL {
        let answer = try await checks(for: [(id, ChromeWebStore.noVersion)])[id]
        if case let .unavailable(status) = answer { throw StoreDownloadError.unavailable(status) }
        guard case let .available(_, package, size, sha256) = answer else { throw StoreDownloadError.notInStore }
        return try await download(id, from: package, size: size, sha256: sha256, into: folder)
    }

    /// The package an update check named, kept only from a trusted host and with the size and SHA-256 the check gave.
    func download(_ id: String, from package: URL, size: Int, sha256: String, into folder: URL) async throws -> URL {
        guard let host = package.host(), allows(host) else { throw StoreDownloadError.untrustedHost }
        guard size <= Self.limit else { throw StoreDownloadError.tooLarge }
        let (file, served) = try await session.download(from: package)
        defer { try? FileManager.default.removeItem(at: file) }
        guard (served as? HTTPURLResponse)?.statusCode == 200 else { throw StoreDownloadError.downloadFailed }
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        guard data.count == size else { throw StoreDownloadError.sizeMismatch }
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sha256 else { throw StoreDownloadError.hashMismatch }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let crx = folder.appending(path: "\(id).crx")
        try FileManager.default.moveItem(at: file, to: crx)
        return crx
    }
}
