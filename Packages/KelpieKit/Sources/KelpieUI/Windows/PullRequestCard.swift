import AppKit
import KelpieCore
import SwiftUI

/// The card that shows a branch's pull request beside its glyph. It lives in a child panel that never takes the keys,
/// so typing keeps reaching the terminal while the card shows.
@MainActor
final class PullRequestCard {
    static let width = 320.0

    private unowned let model: WorkspaceModel
    private var hover = CardHover()
    private var anchors: [Space: WeakAnchor] = [:]
    private(set) var panel: CardPanel?
    private var hosting: NSHostingView<PullRequestCardView>?
    private var timer: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []

    init(model: WorkspaceModel) {
        self.model = model
    }

    var shown: Space? {
        hover.shown
    }

    var isPinned: Bool {
        hover.isPinned
    }

    func register(_ anchor: CardAnchorView, for space: Space) {
        anchors[space] = WeakAnchor(view: anchor)
    }

    func unregister(_ anchor: CardAnchorView, for space: Space) {
        guard anchors[space]?.view === anchor else { return }
        anchors[space] = nil
        if hover.shown == space { dismiss() }
    }

    func pointerEntered(glyph space: Space) {
        hover.enter(glyph: space, at: .now)
        settle()
    }

    func pointerEnteredCard() {
        hover.enterCard()
        settle()
    }

    func pointerLeft() {
        hover.leave(at: .now)
        settle()
    }

    func toggle(_ space: Space) throws(CommandError) {
        if hover.shown != space {
            guard model.pullRequest(of: space) != nil else { throw .invalidArguments("no pull request for this space") }
            guard visibleAnchor(of: space) != nil else { throw .invalidArguments("the pull request of this space is not in view") }
        }
        hover.toggle(space)
        settle()
        if let shown = hover.shown, let pullRequest = model.pullRequest(of: shown) { announce(pullRequest) }
    }

    func dismissPinned() {
        if hover.isPinned { dismiss() }
    }

    var snapshot: PullRequestCardSnapshot? {
        guard let space = hover.shown, let panel, panel.parent != nil,
              let pullRequest = model.pullRequest(of: space)
        else { return nil }
        return PullRequestCardSnapshot(window: panel.windowNumber, space: space.argument, number: pullRequest.number, isPinned: hover.isPinned)
    }

    func capture(window number: Int) throws(CaptureError) -> Data? {
        guard let panel, hover.shown != nil, panel.windowNumber == number else { return nil }
        guard let frameView = panel.contentView?.superview else { throw .noWindow }
        return try WindowRender.png(of: frameView)
    }

    func dismiss() {
        hover.dismiss()
        settle()
    }

    /// Places the card again, or hides it when its glyph or its pull request is gone.
    func layout() {
        guard let space = hover.shown, let anchor = visibleAnchor(of: space), let parent = anchor.window, model.pullRequest(of: space) != nil
        else {
            if hover.shown != nil { hover.dismiss() }
            return hide()
        }
        show(space, beside: anchor, in: parent)
    }

    private func visibleAnchor(of space: Space) -> CardAnchorView? {
        guard let anchor = anchors[space]?.view, anchor.window != nil, !anchor.isHiddenOrHasHiddenAncestor, !anchor.visibleRect.isEmpty
        else { return nil }
        return anchor
    }

    /// The card opened from the keyboard sits outside VoiceOver's reach, so its text is read out.
    private func announce(_ pullRequest: PullRequest) {
        let content = PullRequestCardContent(pullRequest)
        let lines = [pullRequest.title, pullRequest.status.label, content.checks?.text, content.review?.text, content.threads?.text, content.branch]
        AccessibilityNotification.Announcement(lines.compactMap(\.self).joined(separator: ", ")).post()
    }

    private func settle() {
        timer?.cancel()
        timer = nil
        let next = hover.settle(at: .now)
        layout()
        guard let next else { return }
        timer = Task { [weak self] in
            guard await (try? Task.sleep(until: next, clock: .continuous)) != nil else { return }
            self?.settle()
        }
    }

    private func show(_ space: Space, beside anchor: NSView, in parent: NSWindow) {
        let view = PullRequestCardView(model: model, space: space)
        let hosting = hosting ?? NSHostingView(rootView: view)
        hosting.rootView = view
        let panel = panel ?? makePanel(hosting: hosting)
        let glyph = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let screen = parent.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? parent.frame
        let size = CGSize(width: Self.width, height: hosting.fittingSize.height)
        panel.setFrame(CardPlacement.frame(of: size, beside: glyph, within: screen), display: true)
        guard panel.parent !== parent else { return }
        panel.parent?.removeChildWindow(panel)
        parent.addChildWindow(panel, ordered: .above)
        observe(parent)
    }

    private func hide() {
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    private func makePanel(hosting: NSHostingView<PullRequestCardView>) -> CardPanel {
        let panel = CardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.transient, .ignoresCycle]
        let content = CardContentView(card: self)
        hosting.autoresizingMask = [.width, .height]
        content.addSubview(hosting)
        panel.contentView = content
        self.hosting = hosting
        self.panel = panel
        return panel
    }

    /// The parent losing the keys covers the window closing too, since closing only hides it.
    private func observe(_ parent: NSWindow) {
        let center = NotificationCenter.default
        let dismiss: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }
        observers.forEach(center.removeObserver)
        observers = [
            center.addObserver(forName: NSWindow.didResignKeyNotification, object: parent, queue: .main, using: dismiss),
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main, using: dismiss),
        ]
    }
}

final class CardPanel: NSPanel {
    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }
}

/// SwiftUI hover may fire only in the key window, and this panel is never key.
private final class CardContentView: NSView {
    private weak var card: PullRequestCard?

    init(card: PullRequestCard) {
        self.card = card
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with _: NSEvent) {
        card?.pointerEnteredCard()
    }

    override func mouseExited(with _: NSEvent) {
        card?.pointerLeft()
    }
}

/// Sits behind a status glyph so the card can find the glyph's frame on screen.
final class CardAnchorView: NSView {
    private weak var card: PullRequestCard?
    private var space: Space?

    func connect(to card: PullRequestCard, space: Space) {
        guard card !== self.card || space != self.space else { return }
        unregister()
        self.card = card
        self.space = space
        if window != nil { card.register(self, for: space) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let card, let space else { return }
        if window == nil { card.unregister(self, for: space) } else { card.register(self, for: space) }
    }

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }

    private func unregister() {
        if let card, let space { card.unregister(self, for: space) }
    }
}

struct CardAnchor: NSViewRepresentable {
    let card: PullRequestCard
    let space: Space

    func makeNSView(context _: Context) -> CardAnchorView {
        CardAnchorView()
    }

    func updateNSView(_ view: CardAnchorView, context _: Context) {
        view.connect(to: card, space: space)
    }
}

private struct WeakAnchor {
    weak var view: CardAnchorView?
}
