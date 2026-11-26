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
    private var column: Column?
    private var page: Page?
    private let slideDuration: TimeInterval
    /// The worker's surface cannot slide with the column, so it waits until the preview has slid in.
    private var holdsSurface = false
    private var reveal: Task<Void, Never>?
    /// The orchestrator's conversation covers its panes, whose surfaces then hide and take no keys.
    private var covers = false
    /// The panes' selected tabs that show their conversation, each over its pane below the strip, as `docs/adr/0008` decides.
    private var conversations: [TabID: ConversationSession] = [:]
    private var conversationHosts: [TabID: NSHostingView<ConversationView>] = [:]
    private var starting: Set<TabID> = []
    private let spinners = StartingSpinners()
    private lazy var coverHost = hosting(ConversationView(model: model, session: model.orchestratorConversation, place: .orchestrator))
    private lazy var columnHost = hosting(WorkerColumnView(model: model, showsPreview: false, animation: nil))
    /// The question a previewed worker waits on, between the preview's header and its terminal.
    private lazy var promptHost = hosting(PreviewPromptSlot(prompt: nil, model: model))
    private lazy var promptSizer = NSHostingController(rootView: PreviewPromptSlot(prompt: nil, model: model))

    /// Above the column's hosting views, so the drag works beside the worker's terminal too.
    private lazy var edge: ColumnEdgeView = {
        _ = columnHost
        _ = promptHost
        let edge = ColumnEdgeView()
        edge.onDrag = { [weak self] point in self?.resizeColumn(toward: point) }
        addSubview(edge)
        return edge
    }()

    private var showsStrips = true

    init(model: WorkspaceModel, slideDuration: TimeInterval = 0.25) {
        self.model = model
        self.slideDuration = slideDuration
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
    func show(
        _ layout: PaneLayout, views: [TabID: NSView], takesFocus: Bool, column: Column? = nil, covers: Bool = false, strips: Bool = true,
        conversations: [TabID: ConversationSession] = [:], starting: Set<TabID> = [],
    ) {
        panes = layout
        self.views = views
        self.starting = starting
        showPage(column.map { $0.preview == nil ? .list : .preview })
        self.column = column
        self.covers = covers
        self.conversations = conversations
        showsStrips = strips
        arrange(takesFocus: takesFocus)
    }

    /// The column gives back room down to its narrowest, so the panes keep their minimum in a narrow window.
    private var columnRoom: Double {
        max(bounds.width - WorkerColumn.terminalMinWidth, min(WorkerColumn.widths.lowerBound, bounds.width))
    }

    private var regions: (panes: CGRect, column: CGRect?) {
        guard let column else { return (bounds, nil) }
        let width = min(WorkerColumn.width(column.width), columnRoom)
        let parts = bounds.divided(atDistance: width, from: column.placement.outerEdge)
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
        var (shown, startingFrames) = arrangeColumn(in: regions.column)
        var conversationTabs: Set<TabID> = []
        arrangeCover(in: regions.panes)
        for pane in panes.panes where !covers {
            guard let rect = frames.panes[pane.id] else { continue }
            let (top, rest) = showsStrips ? split(rect) : (.zero, rect)
            if showsStrips { strip(for: pane.id).frame = backingAlignedRect(top, options: .alignAllEdgesNearest) }
            if let session = conversations[pane.selected] {
                let host = conversationHost(for: pane.selected, session: session)
                host.frame = backingAlignedRect(rest, options: .alignAllEdgesNearest)
                host.isHidden = false
                conversationTabs.insert(pane.selected)
                continue
            }
            let frame = backingAlignedRect(rest, options: .alignAllEdgesNearest)
            startingFrames[pane.selected] = views[pane.selected] == nil || starting.contains(pane.selected) ? frame : nil
            guard let view = views[pane.selected] else { continue }
            view.frame = frame
            view.isHidden = false
            shown.append(view)
        }
        hideConversations(except: conversationTabs)
        spinners.place(over: startingFrames, in: self)
        for (id, strip) in strips where covers || !showsStrips || frames.panes[id] == nil {
            strip.removeFromSuperview()
            strips[id] = nil
        }
        arrange(covers ? [] : frames.dividers)
        let focusedTab = covers ? nil : panes.focusedTerminal
        let focused = focusedTab.flatMap { conversationTabs.contains($0) ? conversationHosts[$0] : views[$0] }
        if focused !== selected {
            selected = focused
            if let focused, takesFocus {
                if let tab = focusedTab, let session = conversations[tab], conversationTabs.contains(tab) {
                    session.focusRequest += 1
                } else {
                    window?.makeFirstResponder(focused)
                }
            }
        }
        for surface in surfaces.allObjects where !shown.contains(where: { $0 === surface }) {
            surface.isHidden = true
        }
    }

    /// Returns the previewed worker's surface when it shows, so the stack does not hide it, and its frame while its terminal is blank.
    private func arrangeColumn(in rect: CGRect?) -> ([NSView], [TabID: CGRect]) {
        guard let column, let rect else {
            if columnHost.superview != nil { columnHost.isHidden = true }
            if edge.superview != nil { edge.isHidden = true }
            arrangePrompt(nil, in: .zero)
            return ([], [:])
        }
        let inner = column.placement.innerEdge
        let widest = min(WorkerColumn.widths.upperBound, columnRoom)
        edge.place(along: inner, of: rect, directions: column.placement.directions(width: rect.width, widest: widest))
        let content = rect.divided(atDistance: min(ColumnEdgeView.width, rect.width), from: inner).remainder
        let parts = content.divided(atDistance: min(Guest.headerHeight, content.height), from: .minYEdge)
        let surface = holdsSurface ? nil : column.preview?.surface
        columnHost.frame = backingAlignedRect(surface == nil ? content : parts.slice, options: .alignAllEdgesNearest)
        columnHost.isHidden = false
        guard let surface else {
            arrangePrompt(nil, in: .zero)
            return ([], [:])
        }
        let below = arrangePrompt(column.preview?.prompt, in: parts.remainder)
        surface.frame = backingAlignedRect(below, options: .alignAllEdgesNearest)
        surface.isHidden = false
        guard let terminal = column.preview?.terminal, starting.contains(terminal) else { return ([surface], [:]) }
        return ([surface], [terminal: surface.frame])
    }

    /// Only a move between the list and the preview slides. A column that was hidden shows its page at once.
    private func showPage(_ next: Page?) {
        guard next != page else { return }
        let slides = page != nil && next != nil && slideDuration > 0 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        page = next
        if let next {
            columnHost.rootView = WorkerColumnView(model: model, showsPreview: next == .preview, animation: slides ? .snappy(duration: slideDuration) : nil)
        }
        reveal?.cancel()
        holdsSurface = slides && next == .preview
        guard holdsSurface else { return }
        reveal = Task { [weak self, slideDuration] in
            try? await Task.sleep(for: .seconds(slideDuration))
            guard !Task.isCancelled, let self else { return }
            holdsSurface = false
            arrange(takesFocus: false)
        }
    }

    func place(_ placement: WorkerPlacement) {
        column?.placement = placement
        arrange(takesFocus: false)
    }

    private func resizeColumn(toward point: CGPoint) {
        guard let placement = column?.placement else { return }
        model.resizeWorkerColumn(to: placement.outerEdge == .maxXEdge ? bounds.maxX - point.x : point.x - bounds.minX)
        column?.width = model.workerColumnWidth
        arrange(takesFocus: false)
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

private extension TerminalStack {
    func hosting<Content: View>(_ root: Content) -> NSHostingView<Content> {
        let host = StillHostingView(rootView: root)
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
        return host
    }

    /// One hosting view per terminal, kept while its conversation lives, so the list keeps its scroll position across switches.
    func conversationHost(for tab: TabID, session: ConversationSession) -> NSHostingView<ConversationView> {
        if let host = conversationHosts[tab], host.rootView.session === session { return host }
        conversationHosts[tab]?.removeFromSuperview()
        let host = hosting(ConversationView(model: model, session: session, place: .tab))
        conversationHosts[tab] = host
        return host
    }

    func hideConversations(except shown: Set<TabID>) {
        for (tab, host) in conversationHosts where !shown.contains(tab) {
            if model.conversations[tab] == nil {
                host.removeFromSuperview()
                conversationHosts[tab] = nil
            } else {
                host.isHidden = true
            }
        }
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
