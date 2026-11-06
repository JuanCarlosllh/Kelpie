import Foundation
import KelpieCore
import WebKit

extension ExtensionHost: WKWebExtensionControllerDelegate {
    public func webExtensionController(
        _: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action, for context: WKWebExtensionContext,
        completionHandler: @escaping ((any Error)?) -> Void,
    ) {
        do {
            try present(action)
            completionHandler(nil)
        } catch {
            let id = context.uniqueIdentifier
            Log.extensions.error("popup of \(id, privacy: .public) not shown: \(String(describing: error), privacy: .public)")
            completionHandler(error)
        }
    }

    public func webExtensionController(_: WKWebExtensionController, didUpdate _: WKWebExtension.Action, forExtensionContext _: WKWebExtensionContext) {
        bridge.refreshHeaders()
    }

    public func webExtensionController(
        _: WKWebExtensionController, openOptionsPageFor context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void,
    ) {
        Task {
            do {
                guard let perform = bridge.perform else { throw ExtensionHostError.noWindow }
                try await perform(.openExtensionOptions, ["extension": context.uniqueIdentifier])
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    public func webExtensionController(_: WKWebExtensionController, openWindowsFor _: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        [bridge.window]
    }

    public func webExtensionController(_: WKWebExtensionController, focusedWindowFor _: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        bridge.window
    }

    public func webExtensionController(
        _: WKWebExtensionController, openNewTabUsing configuration: WKWebExtension.TabConfiguration, for _: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void,
    ) {
        Task {
            do {
                try await completionHandler(bridge.openTab(configuration), nil)
            } catch {
                completionHandler(nil, error)
            }
        }
    }

    public func webExtensionController(
        _: WKWebExtensionController, openNewWindowUsing _: WKWebExtension.WindowConfiguration, for _: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionWindow)?, (any Error)?) -> Void,
    ) {
        completionHandler(nil, ExtensionHostError.oneWindow)
    }

    /// Install granted what the extension asked for, and Kelpie has no prompt for more at run time.
    public func webExtensionController(
        _: WKWebExtensionController, promptForPermissions _: Set<WKWebExtension.Permission>, in _: (any WKWebExtensionTab)?,
        for context: WKWebExtensionContext, completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void,
    ) {
        Log.extensions.info("extension \(context.uniqueIdentifier, privacy: .public) asked for more permissions, denied")
        completionHandler([], nil)
    }

    public func webExtensionController(
        _: WKWebExtensionController, promptForPermissionToAccess _: Set<URL>, in _: (any WKWebExtensionTab)?,
        for context: WKWebExtensionContext, completionHandler: @escaping (Set<URL>, Date?) -> Void,
    ) {
        Log.extensions.info("extension \(context.uniqueIdentifier, privacy: .public) asked for more sites, denied")
        completionHandler([], nil)
    }

    public func webExtensionController(
        _: WKWebExtensionController, promptForPermissionMatchPatterns _: Set<WKWebExtension.MatchPattern>, in _: (any WKWebExtensionTab)?,
        for context: WKWebExtensionContext, completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void,
    ) {
        Log.extensions.info("extension \(context.uniqueIdentifier, privacy: .public) asked for more sites, denied")
        completionHandler([], nil)
    }
}
