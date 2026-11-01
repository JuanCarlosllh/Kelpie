import AppKit
import KelpieCore

/// SwiftUI sizes the sidebar but never reports a drag of its divider, so the width is read from the AppKit split view item.
@MainActor
final class SidebarSplit {
    static let widths = 200.0 ... 400.0
    static let standardWidth = 280.0

    let split: NSSplitView
    private let item: NSSplitViewItem
    private let model: WorkspaceModel
    private var observer: NSObjectProtocol?

    init?(in window: NSWindow, model: WorkspaceModel) {
        window.contentView?.layoutSubtreeIfNeeded()
        guard let (split, item) = window.contentView.flatMap(Self.sidebar(in:)) else {
            Log.layout.error("the sidebar split view was not found, so its width is not kept")
            return nil
        }
        self.split = split
        self.item = item
        self.model = model
        observer = NotificationCenter.default.addObserver(forName: NSSplitView.didResizeSubviewsNotification, object: split, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.resized() }
        }
    }

    var width: Double {
        item.viewController.view.frame.width
    }

    /// The column holds the floating sidebar and the margin around its glass.
    var columnWidth: Double {
        (split.arrangedSubviews.first ?? item.viewController.view).frame.width
    }

    private func resized() {
        model.resizeSidebar(to: width)
    }

    /// The inspector wraps the sidebar's split view in a split view of its own.
    private static func sidebar(in view: NSView) -> (NSSplitView, NSSplitViewItem)? {
        let item = ((view as? NSSplitView)?.delegate as? NSSplitViewController)?.splitViewItems.first { $0.behavior == .sidebar }
        if let split = view as? NSSplitView, let item { return (split, item) }
        return view.subviews.lazy.compactMap(sidebar(in:)).first
    }
}
