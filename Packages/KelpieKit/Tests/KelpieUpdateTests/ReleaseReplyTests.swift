import Foundation
import KelpieCore
@testable import KelpieUpdate
import Testing

struct ReleaseReplyTests {
    private let current = SemanticVersion(major: 0, minor: 2, patch: 0)

    static func reply(tag: String = "v0.3.0", asset: String = "Kelpie-0.3.0-arm64.zip", digest: String? = "sha256:ABC123") -> Data {
        let digestField = digest.map { #""digest": "\#($0)","# } ?? ""
        return Data("""
        {"tag_name": "\(tag)", "draft": false, "assets": [
          {"name": "notes.txt", "size": 4, \(digestField) "browser_download_url": "https://github.com/o/k/releases/download/\(tag)/notes.txt"},
          {"name": "\(asset)", "size": 1234, \(digestField) "browser_download_url": "https://github.com/o/k/releases/download/\(tag)/\(asset)"}
        ]}
        """.utf8)
    }

    @Test func aNewerReleaseNamesItsZipWithSizeAndHash() throws {
        let update = try #require(try ReleaseReply.update(from: Self.reply(), newerThan: current))
        #expect(update.version == SemanticVersion(major: 0, minor: 3, patch: 0))
        #expect(update.download.lastPathComponent == "Kelpie-0.3.0-arm64.zip")
        #expect(update.size == 1234)
        #expect(update.sha256 == "ABC123")
    }

    @Test(arguments: ["v0.2.0", "v0.1.9"])
    func theSameOrAnOlderReleaseIsNoUpdate(tag: String) throws {
        #expect(try ReleaseReply.update(from: Self.reply(tag: tag), newerThan: current) == nil)
    }

    @Test func aReleaseWithoutTheAppIsAnError() {
        #expect(throws: UpdateError.noAsset(SemanticVersion(major: 0, minor: 3, patch: 0))) {
            try ReleaseReply.update(from: Self.reply(asset: "Kelpie-0.3.0-x86_64.zip"), newerThan: current)
        }
    }

    @Test(arguments: [
        ReleaseReplyTests.reply(digest: nil), ReleaseReplyTests.reply(digest: "md5:abc"), ReleaseReplyTests.reply(tag: "nightly"),
        Data("{}".utf8), Data("<html>".utf8),
    ])
    func anUnexpectedReplyIsRefused(data: Data) {
        #expect(throws: UpdateError.badReply) { try ReleaseReply.update(from: data, newerThan: current) }
    }
}
