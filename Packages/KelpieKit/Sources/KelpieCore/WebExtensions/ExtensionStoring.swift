import Foundation

public enum ExtensionStoreError: Error, Equatable, CustomStringConvertible {
    case readOnly
    case saveFailed
    case notAPackage
    case holdsLink
    case tooLarge
    case badVersion
    case badID
    case copyFailed

    public var description: String {
        switch self {
        case .readOnly: "the extension list could not be read, so Kelpie will not overwrite it, see scripts/logs.sh"
        case .saveFailed: "the extension list could not be saved, see scripts/logs.sh"
        case .notAPackage: "an extension must be a folder, a ZIP or a CRX file"
        case .holdsLink: "the extension holds a symbolic link or a special file, which Kelpie does not copy"
        case .tooLarge: "the extension is larger than 64 MiB or holds more than 10,000 files"
        case .badVersion: "the extension's version must be one to four numbers separated by dots"
        case .badID: "the extension id must be 32 letters from a to p"
        case .copyFailed: "the extension could not be copied, see scripts/logs.sh"
        }
    }
}

/// The installed list and the packages WebKit loads, one folder per checkout. The package calls block, so run them off the main actor.
@MainActor
public protocol ExtensionStoring: AnyObject, Sendable {
    func load() -> InstalledExtensions
    func save(_ installed: InstalledExtensions) throws(ExtensionStoreError)
    /// Deletes packages that no entry uses and drops entries whose package is gone, as launch does.
    func reconcile() -> InstalledExtensions
    nonisolated func copyPackage(from source: URL, id: String, version: String) throws(ExtensionStoreError) -> URL
    nonisolated func package(id: String, version: String) -> URL?
    nonisolated func removePackages(of id: String)
}
