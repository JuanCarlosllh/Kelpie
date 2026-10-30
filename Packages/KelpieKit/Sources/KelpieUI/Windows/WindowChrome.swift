import AppKit
import SwiftUI

@MainActor
enum WindowChrome {
    static func window(hosting root: some View, toolbar delegate: WindowToolbar) -> NSWindow {
        let host = NSHostingController(rootView: root)
        // Toolbar bridging lets SwiftUI show the hidden title again on any preference change.
        host.sceneBridgingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask.insert(.fullSizeContentView)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.tabbingMode = .disallowed
        // An empty toolbar is what moves the buttons into the sidebar, as in Finder.
        let toolbar = NSToolbar()
        toolbar.delegate = delegate
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        return window
    }
}
