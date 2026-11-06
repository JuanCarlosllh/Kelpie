import CryptoKit
import Foundation
import KelpieCore
@testable import KelpieUI
import Security
import Testing

/// A real update service and package host over TLS on 127.0.0.1, with a session that trusts only the test certificate.
final class StoreDownloadsTests {
    private static let id = "ddkjiahejlhfcafbddmgiahcphecmpfh"
    private static let package = Data((0 ..< 4096).map { UInt8($0 % 251) })
    private let folder = FileManager.default.temporaryDirectory.appending(path: "kelpie-store-\(UUID().uuidString)")

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func reply(codebase: String, size: Int? = nil, sha256: String? = nil) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?><gupdate xmlns="http://www.google.com/update2/response" protocol="2.0">\
        <app appid="\(id)" status="ok"><updatecheck codebase="\(codebase)" size="\(size ?? package.count)" \
        hash_sha256="\(sha256 ?? hex(package))" status="ok" version="1.2"/></app></gupdate>
        """
    }

    /// The package host and the service are one server, so each test serves the reply that names its own package URL.
    private func fetch(reply make: @escaping @Sendable (URL) -> String) async throws -> URL {
        let package = Self.package
        let server = try await LoopbackServer(identity: TestTLS.identity()) { base in
            [
                "/service": .init(headers: ["Content-Type": "text/xml"], body: make(base.appending(path: "package.crx"))),
                "/package.crx": .init(headers: ["Content-Type": "application/x-chrome-extension"], body: "", data: package),
            ]
        }
        defer { server.stop() }
        let downloads = StoreDownloads(service: server.url("/service"), session: TestTLS.session, allows: { $0 == "127.0.0.1" })
        return try await downloads.fetch(Self.id, into: folder)
    }

    @Test("Catches: a package kept without its size and hash checked, or written somewhere the installer does not look")
    func aMatchingPackageIsKept() async throws {
        let crx = try await fetch { Self.reply(codebase: $0.absoluteString) }

        #expect(crx == folder.appending(path: "\(Self.id).crx"))
        #expect(try Data(contentsOf: crx) == Self.package)
    }

    @Test("Catches: a package that does not match the update check installed anyway", arguments: [
        ("hash", StoreDownloadError.hashMismatch), ("size", .sizeMismatch), ("over", .tooLarge),
    ])
    func aPackageThatDoesNotMatchLeavesNothing(change: String, error: StoreDownloadError) async throws {
        await #expect(throws: error) {
            try await fetch { base in
                switch change {
                case "hash": Self.reply(codebase: base.absoluteString, sha256: String(repeating: "0", count: 64))
                case "size": Self.reply(codebase: base.absoluteString, size: 4095)
                default: Self.reply(codebase: base.absoluteString, size: 67_108_865)
                }
            }
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test("Catches: a package fetched over plain http or from a host the store does not use, where anyone on the path can swap it")
    func anUntrustedCodebaseLeavesNothing() async throws {
        await #expect(throws: UpdateReplyError.self) { try await fetch { _ in Self.reply(codebase: "http://127.0.0.1:1/package.crx") } }
        await #expect(throws: StoreDownloadError.untrustedHost) { try await fetch { _ in Self.reply(codebase: "https://evil.example/package.crx") } }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test("Catches: an id the store does not know installed as an empty or wrong package")
    func anUnknownExtensionLeavesNothing() async throws {
        await #expect(throws: StoreDownloadError.unavailable("error-unknownApplication")) {
            try await fetch { _ in
                #"<gupdate xmlns="http://www.google.com/update2/response" protocol="2.0">"#
                    + #"<app appid="ddkjiahejlhfcafbddmgiahcphecmpfh" status="error-unknownApplication"/></gupdate>"#
            }
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test("Catches: a reply that leaves the id out or has no update read as another failure, or as a package", arguments: [
        #"<gupdate xmlns="http://www.google.com/update2/response" protocol="2.0"></gupdate>"#,
        #"<gupdate xmlns="http://www.google.com/update2/response" protocol="2.0"><app appid="ddkjiahejlhfcafbddmgiahcphecmpfh" status="ok">"#
            + #"<updatecheck status="noupdate"/></app></gupdate>"#,
    ])
    func aReplyWithoutAPackageIsNotInTheStore(reply: String) async throws {
        await #expect(throws: StoreDownloadError.notInStore) { try await fetch { _ in reply } }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func onlyGoogleHostsServePackages() {
        #expect(StoreDownloads.googleHosts("clients2.google.com"))
        #expect(StoreDownloads.googleHosts("clients2.googleusercontent.com"))
        #expect(!StoreDownloads.googleHosts("googleusercontent.com.evil.example"))
        #expect(!StoreDownloads.googleHosts("evilgoogleusercontent.com"))
        #expect(!StoreDownloads.googleHosts("clients2.google.com.evil.example"))
        #expect(!StoreDownloads.googleHosts("x.googleusercontent.com.evil.example"))
        #expect(!StoreDownloads.googleHosts("google.com"))
        #expect(StoreDownloads.limit == 67_108_864)
    }

    @Test("Catches: the default allow-list letting any host serve the package, because every other test passes its own")
    func theDefaultAllowListRefusesALocalHost() async throws {
        let server = try await LoopbackServer(identity: TestTLS.identity()) { base in
            ["/service": .init(headers: ["Content-Type": "text/xml"], body: Self.reply(codebase: base.appending(path: "package.crx").absoluteString))]
        }
        defer { server.stop() }

        await #expect(throws: StoreDownloadError.untrustedHost) {
            try await StoreDownloads(service: server.url("/service"), session: TestTLS.session).fetch(Self.id, into: self.folder)
        }
    }
}

/// The certificate in `Fixtures/loopback-tls.p12` is self-signed for 127.0.0.1, and only this session trusts it.
enum TestTLS {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures")

    static func identity() throws -> SecIdentity {
        let data = try Data(contentsOf: fixtures.appending(path: "loopback-tls.p12"))
        var items: CFArray?
        // Memory only, or every run adds the test identity to the login keychain.
        let options = [kSecImportExportPassphrase: "kelpie", kSecImportToMemoryOnly: true] as [CFString: Any]
        let status = SecPKCS12Import(data as CFData, options as CFDictionary, &items)
        guard status == errSecSuccess, let first = (items as? [[CFString: Any]])?.first, let identity = first[kSecImportItemIdentity] else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [NSLocalizedDescriptionKey: "PKCS12 import failed"])
        }
        // swiftlint:disable:next force_cast
        return identity as! SecIdentity
    }

    static let session = URLSession(configuration: .ephemeral, delegate: Trust(), delegateQueue: nil)

    private final class Trust: NSObject, URLSessionDelegate {
        private let certificate = (try? Data(contentsOf: TestTLS.fixtures.appending(path: "loopback-tls.cer")))
            .flatMap { SecCertificateCreateWithData(nil, $0 as CFData) }

        func urlSession(
            _: URLSession, didReceive challenge: URLAuthenticationChallenge,
        ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            guard let trust = challenge.protectionSpace.serverTrust, let certificate,
                  let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first,
                  SecCertificateCopyData(leaf) == SecCertificateCopyData(certificate) else { return (.cancelAuthenticationChallenge, nil) }
            return (.useCredential, URLCredential(trust: trust))
        }
    }
}
