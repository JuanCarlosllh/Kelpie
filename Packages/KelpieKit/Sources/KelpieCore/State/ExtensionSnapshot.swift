/// An installed extension as `state` reports it, so agents and smoke can check what runs and why.
public struct ExtensionSnapshot: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let version: String
    public let source: String
    public let enabled: Bool
    public let loaded: Bool
    public let permissions: [String]
    public let sites: [String]
    public let unsupported: [String]
    public let errors: [String]
    /// The badge of the extension's button for no tab, or nil while it is not running or shows no badge.
    public let badge: String?
    public let update: InstalledExtension.PendingUpdate?

    public init(
        _ installed: InstalledExtension, loaded: Bool, unsupported: [String] = [], errors: [String] = [], badge: String? = nil,
    ) {
        id = installed.id
        name = installed.name
        version = installed.version
        source = switch installed.source {
        case let .file(path): path
        case .store: "store"
        }
        enabled = installed.enabled
        self.loaded = loaded
        permissions = installed.permissions
        sites = installed.sites
        self.unsupported = unsupported
        self.errors = errors
        self.badge = badge
        update = installed.pendingUpdate
    }
}

/// The popup of an extension's button while it shows, with the window it lives in.
public struct ExtensionPopupSnapshot: Codable, Sendable, Equatable {
    public let `extension`: String
    public let terminal: TabID
    public let window: Int?

    public init(extension: String, terminal: TabID, window: Int?) {
        self.extension = `extension`
        self.terminal = terminal
        self.window = window
    }
}
