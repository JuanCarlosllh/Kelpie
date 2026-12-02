import Foundation
import KelpieCore

/// The running app, when it may replace itself. Only the release workflow sets the repository, so a build from source never updates.
public struct UpdateInstallation: Sendable {
    public static let repositoryKey = "KelpieUpdateRepository"

    public let repository: String
    public let app: URL
    public let bundleID: String
    public let version: SemanticVersion

    public init(repository: String, app: URL, bundleID: String, version: SemanticVersion) {
        self.repository = repository
        self.app = app
        self.bundleID = bundleID
        self.version = version
    }

    public static func current(_ bundle: Bundle) -> Result<UpdateInstallation, UpdateError> {
        let info = bundle.infoDictionary ?? [:]
        let repository = info[repositoryKey] as? String ?? ""
        guard !repository.isEmpty else { return .failure(.unavailable("this build was not made by the release workflow")) }
        guard isRepository(repository) else { return .failure(.unavailable("\(repository) is not a GitHub repository")) }
        guard let bundleID = bundle.bundleIdentifier, let version = (info["CFBundleShortVersionString"] as? String).flatMap(SemanticVersion.init) else {
            return .failure(.unavailable("the app has no bundle id or version"))
        }
        let app = bundle.bundleURL
        guard !app.path.contains("/AppTranslocation/") else {
            return .failure(.unavailable("macOS runs it from a read-only copy, so move Kelpie to the Applications folder"))
        }
        let files = FileManager.default
        guard files.isWritableFile(atPath: app.path), files.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
            return .failure(.unavailable("Kelpie cannot write to \(app.deletingLastPathComponent().path)"))
        }
        return .success(UpdateInstallation(repository: repository, app: app, bundleID: bundleID, version: version))
    }

    static func isRepository(_ text: String) -> Bool {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        return parts.count == 2 && parts.allSatisfy { part in
            !part.isEmpty && part != "." && part != ".." && part.unicodeScalars.allSatisfy { $0.isASCII && allowed.contains($0) }
        }
    }
}
