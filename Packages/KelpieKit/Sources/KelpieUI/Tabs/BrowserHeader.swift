import AppKit
import KelpieCore
import SwiftUI

struct BrowserHeader: View {
    /// What an extension's toolbar button shows for this tab, from its action.
    struct Extension: Equatable, Identifiable {
        let id: String
        let label: String
        let badge: String
        let isEnabled: Bool
        var icon: NSImage?

        /// WebKit draws a new icon on every read, so the image takes no part in equality.
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.id == rhs.id && lhs.label == rhs.label && lhs.badge == rhs.badge && lhs.isEnabled == rhs.isEnabled
        }
    }

    struct State: Equatable {
        /// Below this width the extension buttons fold into the puzzle menu, so the address field keeps its room.
        static let foldWidth = 700.0

        var canGoBack = false
        var canGoForward = false
        var isLoading = false
        var inspector = BrowserContent.Inspector.hidden
        var problem: String?
        var extensions: [Extension] = []
        var storeID: String?
        var folds = false
    }

    let state: State
    let field: NSTextField
    let run: (CommandDescriptor, [String: String]) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(CommandDescriptor.browserBack.title, systemImage: "chevron.left") { run(.browserBack, [:]) }
                .disabled(!state.canGoBack)
                .help("Show the previous page")
            Button(CommandDescriptor.browserForward.title, systemImage: "chevron.right") { run(.browserForward, [:]) }
                .disabled(!state.canGoForward)
                .help("Show the next page")
            Button(
                state.isLoading ? CommandDescriptor.stopBrowser.title : CommandDescriptor.reloadBrowser.title,
                systemImage: state.isLoading ? "xmark" : "arrow.clockwise",
            ) { run(state.isLoading ? .stopBrowser : .reloadBrowser, [:]) }
                .help(state.isLoading ? "Stop loading this page" : "Reload this page")
            AddressField(field: field)
            if let problem = state.problem {
                Label {
                    Text(verbatim: problem).lineLimit(1).truncationMode(.tail)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .labelStyle(.titleAndIcon)
                .foregroundStyle(.secondary)
                .help(problem)
                .layoutPriority(-1)
            }
            if let id = state.storeID {
                Button("Add to Kelpie", systemImage: "plus.square.on.square") { run(.installExtension, ["store": id]) }
                    .labelStyle(.titleAndIcon)
                    .help("Install this extension from the Chrome Web Store")
            }
            if !state.folds {
                ForEach(state.extensions) { item in
                    ExtensionButton(item: item) { run(.extensionAction, ["extension": item.id]) }
                }
            }
            ExtensionMenu(state: state, run: run)
            Button(CommandDescriptor.clearBrowserData.title, systemImage: "trash") { run(.clearBrowserData, [:]) }
                .help("Clear the cache, cookies and other website data of every browser tab")
            Toggle(CommandDescriptor.inspectBrowser.title, systemImage: "hammer", isOn: Binding(
                get: { state.inspector == .docked || state.inspector == .window },
                set: { _ in run(.inspectBrowser, [:]) },
            ))
            .toggleStyle(.button)
            .help(state.inspector == .unavailable ? "Open the Web Inspector from Safari's Develop menu" : CommandDescriptor.inspectBrowser.title)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.callout)
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}

/// The content owns the field, so ⌘L and the tests reach the same AppKit view the header shows.
private struct AddressField: NSViewRepresentable {
    let field: NSTextField

    func makeNSView(context _: Context) -> NSTextField {
        field
    }

    func updateNSView(_: NSTextField, context _: Context) {}
}

/// Return loads what was typed and Escape gives it up, as Safari's field does.
final class AddressFieldKeys: NSObject, NSTextFieldDelegate {
    var submit: () -> Void = {}
    var cancel: () -> Void = {}

    func control(_: NSControl, textView _: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            submit()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            cancel()
            return true
        default:
            return false
        }
    }
}

/// An extension's toolbar button: its icon, with its badge text over the corner.
private struct ExtensionButton: View {
    let item: BrowserHeader.Extension
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(verbatim: item.label)
            } icon: {
                if let icon = item.icon {
                    Image(nsImage: icon).resizable().scaledToFit().frame(width: 16, height: 16)
                } else {
                    Image(systemName: "puzzlepiece.extension")
                }
            }
        }
        .labelStyle(.iconOnly)
        .overlay(alignment: .topTrailing) {
            if !item.badge.isEmpty {
                Text(verbatim: item.badge).font(.system(size: 8, weight: .bold)).padding(.horizontal, 2)
                    .background(Capsule().fill(.red)).foregroundStyle(.white).offset(x: 6, y: -4)
            }
        }
        .disabled(!item.isEnabled)
        .help(item.label)
    }
}

/// The puzzle menu holds every extension, and the buttons themselves when the header is too narrow for them.
private struct ExtensionMenu: View {
    let state: BrowserHeader.State
    let run: (CommandDescriptor, [String: String]) -> Void

    var body: some View {
        Menu("Extensions", systemImage: "puzzlepiece.extension") {
            ForEach(state.extensions) { item in
                Menu(state.folds && !item.badge.isEmpty ? "\(item.label) (\(item.badge))" : item.label) {
                    if state.folds { Button("Open") { run(.extensionAction, ["extension": item.id]) }.disabled(!item.isEnabled) }
                    Button(CommandDescriptor.openExtensionOptions.title) { run(.openExtensionOptions, ["extension": item.id]) }
                    Button("Turn Off") { run(.enableExtension, ["extension": item.id, "enabled": "false"]) }
                    Button(CommandDescriptor.removeExtension.title) { run(.removeExtension, ["extension": item.id]) }
                }
            }
            if !state.extensions.isEmpty { Divider() }
            Button(CommandDescriptor.installExtension.title) { run(.installExtension, [:]) }
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Extensions")
    }
}
