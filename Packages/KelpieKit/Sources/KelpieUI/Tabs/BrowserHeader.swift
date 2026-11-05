import AppKit
import KelpieCore
import SwiftUI

struct BrowserHeader: View {
    struct State: Equatable {
        var canGoBack = false
        var canGoForward = false
        var isLoading = false
        var inspector = BrowserContent.Inspector.hidden
        var problem: String?
    }

    let state: State
    let field: NSTextField
    let run: (CommandDescriptor) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(CommandDescriptor.browserBack.title, systemImage: "chevron.left") { run(.browserBack) }
                .disabled(!state.canGoBack)
            Button(CommandDescriptor.browserForward.title, systemImage: "chevron.right") { run(.browserForward) }
                .disabled(!state.canGoForward)
            Button(
                state.isLoading ? CommandDescriptor.stopBrowser.title : CommandDescriptor.reloadBrowser.title,
                systemImage: state.isLoading ? "xmark" : "arrow.clockwise",
            ) { run(state.isLoading ? .stopBrowser : .reloadBrowser) }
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
            Button(CommandDescriptor.clearBrowserData.title, systemImage: "trash") { run(.clearBrowserData) }
                .help("Clear the cache, cookies and other website data of every browser tab")
            Toggle(CommandDescriptor.inspectBrowser.title, systemImage: "hammer", isOn: Binding(
                get: { state.inspector == .docked || state.inspector == .window },
                set: { _ in run(.inspectBrowser) },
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
