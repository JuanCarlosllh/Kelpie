import AppKit
import SwiftUI

/// The header over the page and its docked inspector. It hands the keys to the web view, and tells the tab when it first shows.
final class BrowserPage: NSView {
    static let headerHeight = 30.0
    private let header = NSHostingView(rootView: AnyView(EmptyView()))
    private let body: InspectorDock
    var onFirstShow: (() -> Void)?
    /// Called when the width crosses the header's fold width, so the extension buttons fold or unfold.
    var onFold: (() -> Void)?
    private var folded: Bool?

    init(body: InspectorDock) {
        self.body = body
        super.init(frame: .zero)
        header.safeAreaRegions = []
        addSubview(header)
        addSubview(body)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override func becomeFirstResponder() -> Bool {
        window?.makeFirstResponder(body.webView) ?? false
    }

    func show(_ view: some View) {
        header.rootView = AnyView(view)
    }

    override func layout() {
        super.layout()
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight)
        body.frame = NSRect(x: 0, y: Self.headerHeight, width: bounds.width, height: max(0, bounds.height - Self.headerHeight))
        if folded != folds {
            folded = folds
            onFold?()
        }
    }

    var folds: Bool {
        bounds.width > 0 && bounds.width < BrowserHeader.State.foldWidth
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        shownFirst()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        shownFirst()
    }

    private func shownFirst() {
        guard window != nil, !isHiddenOrHasHiddenAncestor, let onFirstShow else { return }
        self.onFirstShow = nil
        onFirstShow()
    }
}
