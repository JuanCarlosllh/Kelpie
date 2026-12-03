import CryptoKit
import Foundation
import KelpieCore
import Synchronization

/// Reads the latest release of the app's public repository and stages its app. TLS and the SHA-256 that GitHub gives for the asset
/// are the integrity, and the staged app must carry the running app's bundle id, the release's version and a valid signature.
public final class GitHubReleases: UpdateSource {
    public static let hosts: Set = ["api.github.com", "github.com", "release-assets.githubusercontent.com"]
    static let limit = 256 << 20
    static let bundleName = "Kelpie.app"
    static let tools = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]

    private let installation: UpdateInstallation
    private let api: URL
    private let session: URLSession
    private let allows: @Sendable (String) -> Bool

    public convenience init(_ installation: UpdateInstallation) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 900
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        self.init(
            installation, api: URL(string: "https://api.github.com")!, session: URLSession(configuration: configuration),
            allows: { GitHubReleases.hosts.contains($0) },
        )
    }

    init(_ installation: UpdateInstallation, api: URL, session: URLSession, allows: @escaping @Sendable (String) -> Bool) {
        self.installation = installation
        self.api = api
        self.session = session
        self.allows = allows
    }

    public func latest(newerThan current: SemanticVersion) async throws(UpdateError) -> AvailableUpdate? {
        var request = URLRequest(url: api.appending(path: "repos/\(installation.repository)/releases/latest"), timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Kelpie", forHTTPHeaderField: "User-Agent")
        let reply: (Data, URLResponse)
        do {
            reply = try await session.data(for: request)
        } catch {
            throw .unreachable
        }
        switch (reply.1 as? HTTPURLResponse)?.statusCode {
        case 200: return try ReleaseReply.update(from: reply.0, newerThan: current)
        // A private repository and one with no release yet both answer 404.
        case 404: return nil
        case 403, 429: throw .rateLimited
        default: throw .unreachable
        }
    }

    public func stage(_ update: AvailableUpdate) async throws(UpdateError) -> StagedUpdate {
        let folder: URL
        do {
            folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: installation.app, create: true)
        } catch {
            throw .cannotInstall("there is no folder for the download on the app's volume")
        }
        do {
            let zip = try await download(update, into: folder)
            try await Self.unpack(zip, into: folder)
            let app = folder.appending(path: Self.bundleName)
            try await verify(app, version: update.version)
            return StagedUpdate(version: update.version, app: app)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    func download(_ update: AvailableUpdate, into folder: URL) async throws(UpdateError) -> URL {
        let host = update.download.host() ?? ""
        guard update.download.scheme == "https", allows(host) else { throw .untrustedHost(host) }
        guard update.size <= Self.limit else { throw .tooLarge }
        var request = URLRequest(url: update.download)
        request.setValue("Kelpie", forHTTPHeaderField: "User-Agent")
        let redirects = RedirectGuard(allows: allows)
        let reply: (URL, URLResponse)
        do {
            reply = try await session.download(for: request, delegate: redirects)
        } catch {
            throw redirects.refused.map(UpdateError.untrustedHost) ?? .downloadFailed
        }
        let zip = folder.appending(path: "update.zip")
        do {
            try FileManager.default.moveItem(at: reply.0, to: zip)
        } catch {
            try? FileManager.default.removeItem(at: reply.0)
            throw .downloadFailed
        }
        if let refused = redirects.refused { throw .untrustedHost(refused) }
        guard (reply.1 as? HTTPURLResponse)?.statusCode == 200, let data = try? Data(contentsOf: zip, options: .alwaysMapped) else { throw .downloadFailed }
        guard data.count == update.size else { throw .sizeMismatch }
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == update.sha256.lowercased() else { throw .hashMismatch }
        return zip
    }

    static func unpack(_ zip: URL, into folder: URL) async throws(UpdateError) {
        let result = try? await ToolProcess.run(["-x", "-k", zip.path, folder.path], tool: "ditto", environment: tools, timeout: .seconds(120))
        try? FileManager.default.removeItem(at: zip)
        guard result?.status == 0 else { throw .unpackFailed }
    }

    func verify(_ app: URL, version: SemanticVersion) async throws(UpdateError) {
        let plist = try? Data(contentsOf: app.appending(path: "Contents/Info.plist"))
        let info = plist.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
        guard let info else { throw .wrongApp("it has no Info.plist") }
        guard info["CFBundleIdentifier"] as? String == installation.bundleID else { throw .wrongApp("it is not \(installation.bundleID)") }
        guard info["CFBundleShortVersionString"] as? String == version.description else { throw .wrongApp("it is not version \(version)") }
        let check = try? await ToolProcess.run(
            ["--verify", "--deep", "--strict", app.path], tool: "codesign", environment: Self.tools, timeout: .seconds(120),
        )
        guard check?.status == 0 else { throw .wrongApp("its signature does not verify") }
    }
}

/// GitHub answers an asset with a redirect to its storage, which must stay on the trusted hosts.
private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    private let allows: @Sendable (String) -> Bool
    private let refusal = Mutex<String?>(nil)

    init(allows: @escaping @Sendable (String) -> Bool) {
        self.allows = allows
    }

    var refused: String? {
        refusal.withLock { $0 }
    }

    func urlSession(
        _: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest request: URLRequest,
    ) async -> URLRequest? {
        let host = request.url?.host() ?? ""
        guard request.url?.scheme == "https", allows(host) else {
            Log.update.error("refused an update download redirect to \(host, privacy: .public)")
            refusal.withLock { $0 = host }
            return nil
        }
        return request
    }
}
