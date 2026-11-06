import Foundation

/// `extension.install` grants everything the extension asks for, so the caller must say so with `grant=all`.
public struct ExtensionInstallRequest: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case path(String)
        case store(id: String)
    }

    public let source: Source

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "store", "grant")
        guard arguments["grant"] == "all" else {
            throw .invalidArguments("grant=all is required, because an install grants every permission and site the extension asks for")
        }
        switch (arguments["path"], arguments["store"]) {
        case let (path?, nil):
            guard path.hasPrefix("/") else { throw .invalidArguments("path must be absolute") }
            source = .path(path)
        case let (nil, store?):
            guard let id = ExtensionID.isValid(store) ? store : URL(string: store).flatMap(ChromeWebStore.extensionID(from:)) else {
                throw .invalidArguments("store must be an extension id or its Chrome Web Store page")
            }
            source = .store(id: id)
        case (nil, nil):
            throw .invalidArguments("path or store is required")
        case (_?, _?):
            throw .invalidArguments("pass path or store, not both")
        }
    }
}

/// `extension.options` opens an extension's options page in a tab of the selected space, or in `pane`.
public struct ExtensionOptionsRequest: Equatable, Sendable {
    public let id: String
    public let pane: PaneID?

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        pane = try rest.takeID("pane").map(PaneID.init)
        try rest.rejectUnknown(allowing: "extension")
        guard let id = rest["extension"], ExtensionID.isValid(id) else { throw .invalidArguments("extension must be an extension id") }
        self.id = id
    }
}

/// `extension.enable` and `extension.remove` name an extension by its id. `enabled=false` turns one off.
public struct ExtensionTargetRequest: Equatable, Sendable {
    public let id: String
    public let enabled: Bool

    public init(arguments: [String: String], takesEnabled: Bool = false) throws(CommandError) {
        var rest = arguments
        if takesEnabled, let text = rest.removeValue(forKey: "enabled") {
            enabled = try Self.flag(text)
        } else {
            enabled = true
        }
        try rest.rejectUnknown(allowing: "extension")
        guard let id = rest["extension"], ExtensionID.isValid(id) else { throw .invalidArguments("extension must be an extension id") }
        self.id = id
    }

    private static func flag(_ text: String) throws(CommandError) -> Bool {
        switch text {
        case "true": true
        case "false": false
        default: throw .invalidArguments("enabled must be true or false")
        }
    }
}

/// `extension.action` runs an extension's toolbar button for a browser tab, or for the focused tab without `terminal`.
public struct ExtensionActionRequest: Equatable, Sendable {
    public let id: String
    public let tab: TabID?

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        tab = try rest.takeID("terminal").map(TabID.init)
        id = try ExtensionTargetRequest(arguments: rest).id
    }
}
