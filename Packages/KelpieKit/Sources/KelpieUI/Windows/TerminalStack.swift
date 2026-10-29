import AppKit
import KelpieCore
import SwiftUI

/// Every surface stays a direct subview for its whole life. Panes only change frames and visibility.
final class TerminalStack: NSView {
    static let stripHeight = 30.0

    private let model: WorkspaceModel
    private let surfaces = NSHashTable<NSView>.weakObjects()
    private var panes = PaneLayout()
    private var views: [TerminalID: NSView] = [:]
    private var strips: [PaneID: NSHostingView<PaneTabs>] = [:]
    private var dividers: [DividerKey: DividerView] = [:]
    private weak var selected: NSView?

    private struct DividerKey: Hashable {
        let pane: PaneID
        let direction: SplitDirection
    }

    init(model: WorkspaceModel) {
        self.model = model
        super.init(frame: .zero)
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

    func show(_ layout: PaneLayout, views: [TerminalID: NSView]) {
        panes = layout
        self.views = views
        arrange()
    }

    override func layout() {
        super.layout()
        arrange()
    }

    private func arrange() {
        let frames = panes.frames(in: bounds)
        var shown: [NSView] = []
        for pane in panes.panes {
            guard let rect = frames.panes[pane.id] else { continue }
            let (top, rest) = rect.divided(atDistance: min(Self.stripHeight, rect.height), from: .minYEdge)
            strip(for: pane.id).frame = backingAlignedRect(top, options: .alignAllEdgesNearest)
            guard let view = views[pane.selected] else { continue }
            view.frame = backingAlignedRect(rest, options: .alignAllEdgesNearest)
            view.isHidden = false
            shown.append(view)
        }
        for (id, strip) in strips where frames.panes[id] == nil {
            strip.removeFromSuperview()
            strips[id] = nil
        }
        arrange(frames.dividers)
        let focused = panes.focusedTerminal.flatMap { views[$0] }
        if focused !== selected {
            selected = focused
            if let focused { window?.makeFirstResponder(focused) }
        }
        for surface in surfaces.allObjects where !shown.contains(where: { $0 === surface }) {
            surface.isHidden = true
        }
    }

    private func strip(for pane: PaneID) -> NSHostingView<PaneTabs> {
        if let strip = strips[pane] { return strip }
        let strip = NSHostingView(rootView: PaneTabs(model: model, pane: pane))
        strip.sizingOptions = []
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
            view.frame = divider.hitRect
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

struct TerminalStackPane: NSViewRepresentable {
    let stack: TerminalStack

    func makeNSView(context _: Context) -> TerminalStack {
        stack
    }

    func updateNSView(_: TerminalStack, context _: Context) {}
}
