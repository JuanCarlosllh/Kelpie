import Foundation
import KelpieCore
import WebKit

extension ExtensionHost {
    /// A folder gets the id Chrome would give it, and a store package lands in a new empty folder that goes when the install ends.
    @discardableResult
    func install(_ request: ExtensionInstallRequest) async throws -> InstalledExtension {
        let id = switch request.source {
        case let .path(path): ExtensionID.forFolder(at: path)
        case let .store(id): id
        }
        guard installing.insert(id).inserted else { throw ExtensionHostError.busy }
        defer { installing.remove(id) }
        switch request.source {
        case let .path(path):
            return try await install(from: URL(fileURLWithPath: path), id: id, origin: .file(path: path))
        case .store:
            let staging = FileManager.default.temporaryDirectory.appending(path: "kelpie-store-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: staging) }
            return try await install(from: downloads.fetch(id, into: staging), id: id, origin: .store, expecting: request.version)
        }
    }

    public func snapshots() -> [ExtensionSnapshot] {
        file.load().extensions.map { entry in
            let context = contexts[entry.id]
            return ExtensionSnapshot(
                entry, loaded: context != nil, unsupported: context.map { ExtensionReview($0.webExtension).unsupported } ?? [],
                errors: context.map { $0.errors.map(\.localizedDescription) } ?? loadFailures[entry.id].map { [$0] } ?? [],
                badge: context?.action(for: nil)?.badgeText.nonEmpty,
            )
        }
    }
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}

/// What the install sheet shows before the user grants everything, read from the package as WebKit parses it.
struct ExtensionReview: Equatable {
    let name: String
    let version: String
    let permissions: [String]
    let sites: [String]
    let unsupported: [String]
    let warnings: [String]

    @MainActor init(_ webExtension: WKWebExtension) {
        name = webExtension.displayName ?? "Extension"
        version = webExtension.version ?? ""
        permissions = webExtension.requestedPermissions.map(\.rawValue).sorted()
        sites = webExtension.allRequestedMatchPatterns.subtracting(webExtension.optionalPermissionMatchPatterns).map(\.string).sorted()
        let kept = Set(webExtension.requestedPermissions.union(webExtension.optionalPermissions).map(\.rawValue))
        unsupported = WebExtensionManifest.unsupported(manifest: webExtension.manifest, recognized: kept)
        warnings = webExtension.errors.map(\.localizedDescription)
    }
}
