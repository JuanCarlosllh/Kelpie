import AppKit
import KelpieCore
import WebKit

extension ExtensionHost {
    /// Each running extension's button for one tab, because an extension can set its badge per tab.
    func buttons(for tab: TabID?) -> [BrowserHeader.Extension] {
        let adapter = tab.flatMap(bridge.adapter(of:))
        return contexts.values.compactMap { context in
            context.action(for: adapter).map { action in
                BrowserHeader.Extension(
                    id: context.uniqueIdentifier, label: action.label, badge: action.badgeText, isEnabled: action.isEnabled,
                    icon: action.icon(for: CGSize(width: 16, height: 16)),
                )
            }
        }
        .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    /// WebKit answers with the popup through `presentActionPopup`, or fires `action.onClicked` when there is none.
    /// A tab the bridge does not know would run the action for the active tab instead, so it fails.
    func performAction(_ id: String, in tab: TabID?) throws {
        guard let context = contexts[id] else { throw ExtensionHostError.notLoaded }
        let adapter = try tab.map { tab in
            guard let adapter = bridge.adapter(of: tab) else { throw ExtensionHostError.noWindow }
            return adapter
        }
        guard context.action(for: adapter)?.isEnabled == true else { throw ExtensionHostError.actionDisabled }
        context.performAction(for: adapter)
    }

    /// The popup hangs under the header of its tab, as Safari's does under its toolbar.
    func present(_ action: WKWebExtension.Action) throws {
        guard action.presentsPopup, let popover = action.popupPopover else { throw ExtensionHostError.noPopup }
        guard let tab = action.associatedTab as? ExtensionTab, let page = bridge.content?(tab.id)?.page, page.window != nil else {
            throw ExtensionHostError.noWindow
        }
        let anchor = NSRect(x: page.bounds.width - 120, y: 0, width: 24, height: BrowserPage.headerHeight)
        popover.behavior = .transient
        popover.show(relativeTo: anchor, of: page, preferredEdge: .maxY)
        popup = ShownPopup(extension: action.webExtensionContext?.uniqueIdentifier ?? "", terminal: tab.id, popover: popover, action: action)
    }
}

/// The popup on screen, for `state`. Its window is the popover's own.
struct ShownPopup {
    let `extension`: String
    let terminal: TabID
    weak var popover: NSPopover?
    weak var action: WKWebExtension.Action?

    var snapshot: ExtensionPopupSnapshot? {
        guard let popover, popover.isShown else { return nil }
        return ExtensionPopupSnapshot(extension: `extension`, terminal: terminal, window: popover.contentViewController?.view.window?.windowNumber)
    }

    /// WebKit keeps running an extension's old background script while any view of its old pages lives, so the popup's view goes at once.
    func close() {
        popover?.close()
        action?.closePopup()
    }
}
