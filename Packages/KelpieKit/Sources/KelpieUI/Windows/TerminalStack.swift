import AppKit
import KelpieCore
import SwiftUI

/// Every surface stays a direct subview for its whole life. Panes only change frames and visibility.
final class TerminalStack: NSView {
    static let stripHeight = 36.0
    static let tabMargin = 6.0

    private let model: WorkspaceModel
    private let surfaces = NSHashTable<NSView>.weakObjects()
    private var panes = PaneLayout()
    private var views: [TabID: NSView] = [:]
    private var strips: [PaneID: StripHostingView] = [:]
    private var dividers: [DividerKey: DividerView] = [:]
    private let overlay = DropOverlay()
    private weak var selected: NSView?
    private var guest: Guest?
    /// The orchestrator's conversation covers its panes, whose surfaces then hide and take no keys.
    private var covers = false
    private lazy var coverHost: NSHostingView<ConversationView> = {
        let host = StillHostingView(rootView: ConversationView(model: model))
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
        return host
    }()

    private lazy var guestHost: NSHostingView<WorkerPreviewView> = {
        let host = StillHostingView(rootView: WorkerPreviewView(model: model))
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
        return host
    }()

    /// The question a previewed worker waits on, between the preview's header and its terminal.
    private lazy var promptHost: NSHostingView<PreviewPromptSlot> = {
        let host = StillHostingView(rootView: PreviewPromptSlot(prompt: nil, model: model))
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
        return host
    }()

    private lazy var promptSizer = NSHostingController(rootView: PreviewPromptSlot(prompt: nil, model: model))

    /// A terminal of another space shown at the right edge, such as a worker's in the orchestrator's space. It stays this stack's subview.
    struct Guest {
        static let headerHeight = 98.0
        static let preferredWidth = 440.0

        /// Nil while the preview shows something other than the terminal.
        let surface: NSView?
        var prompt: AgentPrompt?
    }

    private struct DividerKey: Hashable {
        let pane: PaneID
        let direction: SplitDirection
    }

    private var showsStrips = true

    init(model: WorkspaceModel) {
        self.model = model
        super.init(frame: .zero)
        addSubview(overlay)
        registerForDraggedTypes([TerminalDrag.pasteboardType])
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    func add(_ view: NSView) {
        view.isHidden = true
        surfaces.add(view)
        addSubview(view, positioned: .below, relativeTo: nil)
    }

    /// `strips` false, as in the orchestrator's space, draws its one terminal without a tab strip.
    func show(_ layout: PaneLayout, views: [TabID: NSView], takesFocus: Bool, guest: Guest? = nil, covers: Bool = false, strips: Bool = true) {
        panes = layout
        self.views = views
        self.guest = guest
        self.covers = covers
        showsStrips = strips
        arrange(takesFocus: takesFocus)
    }

    /// The panes keep almost half of the stack, so a narrow window still shows its own terminals.
    private var regions: (panes: CGRect, guest: CGRect?) {
        guard guest != nil else { return (bounds, nil) }
        let width = min(Guest.preferredWidth, bounds.width * 0.55)
        let parts = bounds.divided(atDistance: width, from: .maxXEdge)
        return (parts.remainder, parts.slice)
    }

    override func layout() {
        super.layout()
        arrange(takesFocus: true)
    }

    /// The frame a surface in `pane` would get, also for a space that is not on screen.
    func frame(for pane: PaneID, in layout: PaneLayout) -> CGRect? {
        guard !bounds.isEmpty, let rect = layout.frames(in: regions.panes).panes[pane] else { return nil }
        return backingAlignedRect(split(rect).rest, options: .alignAllEdgesNearest)
    }

    private func arrange(takesFocus: Bool) {
        let interval = Log.signposts.beginInterval("arrange")
        defer { Log.signposts.endInterval("arrange", interval) }
        let regions = regions
        let frames = panes.frames(in: regions.panes)
        var shown = arrangeGuest(in: regions.guest)
        arrangeCover(in: regions.panes)
        for pane in panes.panes where !covers {
            guard let rect = frames.panes[pane.id] else { continue }
            let (top, rest) = showsStrips ? split(rect) : (.zero, rect)
            if showsStrips { strip(for: pane.id).frame = backingAlignedRect(top, options: .alignAllEdgesNearest) }
            guard let view = views[pane.selected] else { continue }
            view.frame = backingAlignedRect(rest, options: .alignAllEdgesNearest)
            view.isHidden = false
            shown.append(view)
        }
        for (id, strip) in strips where covers || !showsStrips || frames.panes[id] == nil {
            strip.removeFromSuperview()
            strips[id] = nil
        }
        arrange(covers ? [] : frames.dividers)
        let focused = covers ? nil : panes.focusedTerminal.flatMap { views[$0] }
        if focused !== selected {
            selected = focused
            if let focused, takesFocus { window?.makeFirstResponder(focused) }
        }
        for surface in surfaces.allObjects where !shown.contains(where: { $0 === surface }) {
            surface.isHidden = true
        }
    }

    /// Returns the guest's surface when it shows, so the stack does not hide it.
    private func arrangeGuest(in rect: CGRect?) -> [NSView] {
        guard let guest, let rect else {
            if guestHost.superview != nil { guestHost.isHidden = true }
            arrangePrompt(nil, in: .zero)
            return []
        }
        let parts = rect.divided(atDistance: min(Guest.headerHeight, rect.height), from: .minYEdge)
        guestHost.frame = backingAlignedRect(guest.surface == nil ? rect : parts.slice, options: .alignAllEdgesNearest)
        guestHost.isHidden = false
        guard let surface = guest.surface else {
            arrangePrompt(nil, in: .zero)
            return []
        }
        let below = arrangePrompt(guest.prompt, in: parts.remainder)
        surface.frame = backingAlignedRect(below.insetBy(dx: 1, dy: 0).offsetBy(dx: 0.5, dy: 0), options: .alignAllEdgesNearest)
        surface.isHidden = false
        return [surface]
    }

    /// Returns what the card leaves of `rect`. It takes at most half, so the terminal stays usable.
    @discardableResult
    private func arrangePrompt(_ prompt: AgentPrompt?, in rect: CGRect) -> CGRect {
        guard let prompt else {
            if promptHost.superview != nil { promptHost.isHidden = true }
            return rect
        }
        let slot = PreviewPromptSlot(prompt: prompt, model: model)
        promptSizer.rootView = slot
        let height = min(promptSizer.sizeThatFits(in: CGSize(width: rect.width, height: .greatestFiniteMagnitude)).height, rect.height / 2)
        let parts = rect.divided(atDistance: height, from: .minYEdge)
        promptHost.rootView = slot
        promptHost.frame = backingAlignedRect(parts.slice, options: .alignAllEdgesNearest)
        promptHost.isHidden = false
        return parts.remainder
    }

    private func arrangeCover(in rect: CGRect) {
        if covers {
            coverHost.frame = backingAlignedRect(rect, options: .alignAllEdgesNearest)
            coverHost.isHidden = false
        } else if coverHost.superview != nil {
            coverHost.isHidden = true
        }
    }

    private func split(_ pane: CGRect) -> (strip: CGRect, rest: CGRect) {
        let height = pane.stripHeight(in: bounds)
        let parts = pane.divided(atDistance: min(height, pane.height), from: .minYEdge)
        return (parts.slice, parts.remainder)
    }

    private func strip(for pane: PaneID) -> StripHostingView {
        if let strip = strips[pane] { return strip }
        let strip = StripHostingView(rootView: PaneTabs(model: model, pane: pane))
        strip.sizingOptions = []
        strip.safeAreaRegions = []
        addSubview(strip)
        strips[pane] = strip
        return strip
    }

    /// Divider views are reused by key, so a drag keeps its view while the layout re-arranges under it.
    private func arrange(_ list: [SplitDivider]) {
        var kept: [DividerKey: DividerView] = [:]
        for divider in list {
            let key = DividerKey(pane: divider.pane, direction: divider.direction)
            let view = dividers[key] ?? makeDivider()
            view.divider = divider
            view.frame = backingAlignedRect(divider.line, options: .alignAllEdgesNearest)
            kept[key] = view
        }
        for (key, view) in dividers where kept[key] == nil {
            view.removeFromSuperview()
        }
        dividers = kept
    }

    private func makeDivider() -> DividerView {
        let view = DividerView()
        view.onDrag = { [weak model] divider, ratio in model?.resize(divider, ratio: ratio) }
        view.onDoubleClick = { [weak model] in model?.run(.equalizePanes) }
        addSubview(view)
        return view
    }
}

extension TerminalStack {
    private struct Drop {
        let pane: PaneID
        let side: Side?
        let highlight: CGRect
    }

    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(info)
    }

    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        guard let drop = drop(info) else {
            overlay.hide()
            return []
        }
        if subviews.last !== overlay { addSubview(overlay, positioned: .above, relativeTo: nil) }
        overlay.show(drop.highlight)
        return .move
    }

    override func draggingExited(_: NSDraggingInfo?) {
        overlay.hide()
    }

    override func draggingEnded(_: NSDraggingInfo) {
        overlay.hide()
    }

    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        overlay.hide()
        guard let drop = drop(info) else { return false }
        model.drop(info.draggingPasteboard.data(forType: TerminalDrag.pasteboardType), onto: drop.pane, side: drop.side)
        return true
    }

    /// SwiftUI starts a tab drag only once per tab view, so the tab comes from the pasteboard of each drag.
    private func drop(_ info: NSDraggingInfo) -> Drop? {
        let point = convert(info.draggingLocation, from: nil)
        guard let (pane, rect) = panes.frames(in: regions.panes).panes.first(where: { $0.value.contains(point) }) else { return nil }
        let body = split(rect).rest
        let side = PaneLayout.dropZone(at: point, in: body)
        let terminal = TerminalDrag.terminal(in: info.draggingPasteboard.data(forType: TerminalDrag.pasteboardType))
        guard model.canDrop(terminal, on: pane, side: side) else { return nil }
        return Drop(pane: pane, side: side, highlight: body.half(toward: side))
    }
}

private final class DropOverlay: NSView {
    private var target: CGRect?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.3).cgColor
        alphaValue = 0
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }

    /// An overlay that is still fading out glides to the new place instead of jumping.
    func show(_ rect: CGRect) {
        guard rect != target else { return }
        target = rect
        if alphaValue <= 0 { frame = rect }
        animate {
            frame = rect
            alphaValue = 1
        }
    }

    func hide() {
        guard target != nil else { return }
        target = nil
        animate { alphaValue = 0 }
    }

    private func animate(_ changes: () -> Void) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return changes() }
        NSAnimationContext.animate(.snappy(duration: 0.2), changes: changes)
    }
}

extension CGRect {
    /// A strip below a split shares the gap above it.
    func stripHeight(in bounds: CGRect) -> Double {
        TerminalStack.stripHeight - (minY <= bounds.minY ? 0 : PaneLayout.gap / 2)
    }
}

private extension CGRect {
    func half(toward side: Side?) -> CGRect {
        switch side {
        case nil: self
        case .left: divided(atDistance: width / 2, from: .minXEdge).slice
        case .right: divided(atDistance: width / 2, from: .maxXEdge).slice
        case .up: divided(atDistance: height / 2, from: .minYEdge).slice
        case .down: divided(atDistance: height / 2, from: .maxYEdge).slice
        }
    }
}

struct TerminalStackPane: NSViewRepresentable {
    let stack: TerminalStack

    func makeNSView(context _: Context) -> TerminalStack {
        stack
    }

    func updateNSView(_: TerminalStack, context _: Context) {}
}

private final class StillHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool {
        false
    }
}

/// A tab drag in the title row must move the tab, not the window.
private final class StripHostingView: NSHostingView<PaneTabs> {
    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2, let target = MiddleClickTarget.target(under: event, in: self) else { return super.otherMouseUp(with: event) }
        target.action()
    }
}
