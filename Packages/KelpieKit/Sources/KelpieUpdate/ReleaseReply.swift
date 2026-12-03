import Foundation
import KelpieCore

/// The fields Kelpie reads from GitHub's latest release. The release workflow names the asset `Kelpie-X.Y.Z-arm64.zip`.
struct ReleaseReply: Decodable {
    let tagName: String
    let assets: [ReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case assets
    }

    static func assetName(_ version: SemanticVersion) -> String {
        "Kelpie-\(version)-arm64.zip"
    }

    static func update(from data: Data, newerThan current: SemanticVersion) throws(UpdateError) -> AvailableUpdate? {
        guard let reply = try? JSONDecoder().decode(ReleaseReply.self, from: data), let version = SemanticVersion(reply.tagName) else {
            throw .badReply
        }
        guard version > current else { return nil }
        guard let asset = reply.assets.first(where: { $0.name == assetName(version) }) else { throw .noAsset(version) }
        guard let digest = asset.digest, digest.hasPrefix("sha256:") else { throw .badReply }
        return AvailableUpdate(version: version, download: asset.browserDownloadURL, size: asset.size, sha256: String(digest.dropFirst(7)))
    }
}

struct ReleaseAsset: Decodable {
    let name: String
    let size: Int
    let digest: String?
    let browserDownloadURL: URL

    enum CodingKeys: String, CodingKey {
        case name, size, digest
        case browserDownloadURL = "browser_download_url"
    }
}
