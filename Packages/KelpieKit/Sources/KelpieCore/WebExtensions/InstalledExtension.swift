import Foundation

/// WebKit saves no grants, so the list keeps every permission and site that Kelpie gives back at each load.
public struct InstalledExtension: Codable, Sendable, Equatable {
    public enum Source: Codable, Sendable, Equatable {
        case file(path: String)
        case store
    }

    /// An update that asks for more than the extension had waits here, with the extension off, until the user grants it.
    public struct PendingUpdate: Codable, Sendable, Equatable {
        public var version: String
        public var added: [String]

        public init(version: String, added: [String]) {
            self.version = version
            self.added = added
        }
    }

    public var id: String
    public var name: String
    public var version: String
    public var source: Source
    public var enabled: Bool
    public var permissions: [String]
    public var sites: [String]
    public var pendingUpdate: PendingUpdate?

    public init(
        id: String, name: String, version: String, source: Source, enabled: Bool = true,
        permissions: [String] = [], sites: [String] = [], pendingUpdate: PendingUpdate? = nil,
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.source = source
        self.enabled = enabled
        self.permissions = permissions
        self.sites = sites
        self.pendingUpdate = pendingUpdate
    }

    /// Chrome's rule for a manifest version. A version names a package folder, so nothing else may reach the disk.
    public static func isValidVersion(_ version: String) -> Bool {
        version.wholeMatch(of: /[0-9]{1,9}(\.[0-9]{1,9}){0,3}/) != nil
    }
}

public struct InstalledExtensions: Codable, Sendable, Equatable {
    public var extensions: [InstalledExtension]
    public var lastChecked: Date?

    public init(extensions: [InstalledExtension] = [], lastChecked: Date? = nil) {
        self.extensions = extensions
        self.lastChecked = lastChecked
    }
}
