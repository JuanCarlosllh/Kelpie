import AppKit
import KelpieCore
import SwiftUI

/// One spinner per tab that has no view yet or whose terminal has shown no text, so its pane never looks empty.
@MainActor
final class StartingSpinners {
    private var hosts: [TabID: NSHostingView<TerminalStarting>] = [:]

    func place(over frames: [TabID: CGRect], in stack: NSView) {
        for (tab, frame) in frames {
            let host = hosts[tab] ?? Self.host(in: stack)
            host.frame = frame
            hosts[tab] = host
        }
        for (tab, host) in hosts where frames[tab] == nil {
            host.removeFromSuperview()
            hosts[tab] = nil
        }
    }

    private static func host(in stack: NSView) -> NSHostingView<TerminalStarting> {
        let host = PassThroughHostingView(rootView: TerminalStarting())
        host.sizingOptions = []
        host.safeAreaRegions = []
        stack.addSubview(host)
        return host
    }
}

/// Fades in only after `delay`, so a shell that prompts at once never flashes it.
struct TerminalStarting: View {
    static let delay: Duration = .milliseconds(300)

    @State private var isShown = false

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Starting…").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(in: .capsule)
        .opacity(isShown ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard await (try? Task.sleep(for: Self.delay)) != nil else { return }
            withAnimation(.easeOut(duration: 0.2)) { isShown = true }
        }
    }
}

/// Clicks, scrolls and drops reach the terminal under the spinner.
private final class PassThroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }
}
