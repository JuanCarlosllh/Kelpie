import Foundation

/// A newer release and the zip of the app it ships.
public struct AvailableUpdate: Equatable, Sendable {
    public let version: SemanticVersion
    public let download: URL
    public let size: Int
    public let sha256: String

    public init(version: SemanticVersion, download: URL, size: Int, sha256: String) {
        self.version = version
        self.download = download
        self.size = size
        self.sha256 = sha256
    }
}

/// A downloaded and verified app, unpacked on the volume of the running one so it can take its place by a rename.
public struct StagedUpdate: Equatable, Sendable {
    public let version: SemanticVersion
    public let app: URL

    public init(version: SemanticVersion, app: URL) {
        self.version = version
        self.app = app
    }
}

public protocol UpdateSource: Sendable {
    /// Nil while the latest release is not newer than `current`, or the releases cannot be seen.
    func latest(newerThan current: SemanticVersion) async throws(UpdateError) -> AvailableUpdate?
    func stage(_ update: AvailableUpdate) async throws(UpdateError) -> StagedUpdate
}

/// Starts what replaces the app once it has quit, and relaunches it.
public protocol UpdateInstalling: Sendable {
    func install(_ update: StagedUpdate, inBackground: Bool) throws(UpdateError)
}

public enum UpdateError: Error, Equatable, Sendable, CustomStringConvertible {
    case unavailable(String)
    case unreachable
    case rateLimited
    case badReply
    case noAsset(SemanticVersion)
    case untrustedHost(String)
    case tooLarge
    case downloadFailed
    case sizeMismatch
    case hashMismatch
    case unpackFailed
    case wrongApp(String)
    case cannotInstall(String)

    public var description: String {
        switch self {
        case let .unavailable(reason): "Kelpie cannot update itself: \(reason)"
        case .unreachable: "GitHub could not be reached"
        case .rateLimited: "GitHub asked to wait before the next check"
        case .badReply: "GitHub answered in an unexpected way"
        case let .noAsset(version): "the release \(version) has no app for Apple silicon"
        case let .untrustedHost(host): "the download pointed at \(host), which Kelpie does not trust"
        case .tooLarge: "the download is larger than 256 MiB"
        case .downloadFailed: "the download failed"
        case .sizeMismatch: "the download does not have the size GitHub gave"
        case .hashMismatch: "the download does not have the SHA-256 GitHub gave"
        case .unpackFailed: "the download could not be unzipped"
        case let .wrongApp(reason): "the downloaded app was refused: \(reason)"
        case let .cannotInstall(reason): "the update could not be installed: \(reason)"
        }
    }
}
