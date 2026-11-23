import AppKit
import KelpieCore
import SwiftUI

struct PaneTabs: View {
    private static let space = "strip"

    let model: WorkspaceModel
    let pane: PaneID
    @State private var midpoints: [TabID: CGFloat] = [:]
    @State private var marker = DropMarker()
    @State private var hovered: TabID?
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let strip = model.panes[pane]
        let tabs = strip?.tabs ?? []
        HStack(spacing: 2) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { slot, tab in
                if marker.slot == slot { InsertionMarker() }
                TerminalTabButton(
                    model: model,
                    pane: pane,
                    tab: tab,
                    isSelected: tab.id == strip?.selected,
                    isFocused: strip?.isFocused == true,
                    isHovered: hovered == tab.id,
                    showsSeparator: separates(slot, in: tabs, selected: strip?.selected),
                    hasSiblings: tabs.count > 1,
                    selection: selection,
                ) { isInside in
                    if isInside {
                        hovered = tab.id
                    } else if hovered == tab.id {
                        hovered = nil
                    }
                }
                .transition(.opacity)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midX } action: { midpoints[tab.id] = $0 }
                .onDrag { TerminalDrag(terminal: tab.id).provider }
            }
            if marker.slot == tabs.count { InsertionMarker() }
            NewTabButton(model: model, pane: pane)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, TerminalStack.tabMargin)
        .padding(.bottom, TerminalStack.tabMargin)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .background { WindowDragArea() }
        .contentShape(.rect)
        .coordinateSpace(.named(Self.space))
        .onDrop(of: [TerminalDrag.type], delegate: StripDrop(model: model, pane: pane, marker: $marker) { location in
            tabs.count { (midpoints[$0.id] ?? .infinity) < location.x }
        })
        .overlay(alignment: .bottom) { Divider() }
        .animation(motion, value: tabs.map(\.id))
        .animation(motion, value: strip?.selected)
    }

    private var motion: Animation? {
        reduceMotion ? nil : .snappy(duration: 0.2)
    }

    /// A separator next to a highlighted tab would cut into its background.
    private func separates(_ slot: Int, in tabs: [TerminalTab], selected: TabID?) -> Bool {
        guard slot + 1 < tabs.count else { return false }
        return ![tabs[slot].id, tabs[slot + 1].id].contains { $0 == selected || $0 == hovered }
    }
}

private struct StripDrop: DropDelegate {
    let model: WorkspaceModel
    let pane: PaneID
    @Binding var marker: DropMarker
    let slot: (CGPoint) -> Int

    func dropEntered(info _: DropInfo) {
        marker.enter()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        marker.move(to: slot(info.location))
        return DropProposal(operation: .move)
    }

    func dropExited(info _: DropInfo) {
        marker.exit()
    }

    func performDrop(info: DropInfo) -> Bool {
        let slot = slot(info.location)
        marker.drop()
        // An item provider takes about 330 ms to hand back the payload, and the drag pasteboard answers at once.
        model.drop(NSPasteboard(name: .drag).data(forType: TerminalDrag.pasteboardType), into: pane, slot: slot)
        return true
    }
}

private struct InsertionMarker: View {
    var body: some View {
        Capsule().fill(Color.accentColor).frame(width: 2, height: 20)
    }
}

/// A click opens a terminal as before. Holding the button or a right-click offers the other kinds of tab.
/// The orchestrator's space offers no Claude Code conversation, which would start a second Claude Code in its folder.
private struct NewTabButton: View {
    let model: WorkspaceModel
    let pane: PaneID

    var body: some View {
        Menu {
            kinds
        } label: {
            Label(CommandDescriptor.newTerminal.title, systemImage: "plus")
        } primaryAction: {
            open(.newTerminal)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .labelStyle(.iconOnly)
        .fixedSize()
        .help("New Terminal, or hold for more")
        .contextMenu { kinds }
        .hoverHighlight()
    }

    @ViewBuilder private var kinds: some View {
        Button(CommandDescriptor.newTerminal.title) { open(.newTerminal) }
        if model.selected != .orchestrator {
            Button(CommandDescriptor.newConversation.title) { open(.newConversation) }
        }
        Button(CommandDescriptor.openBrowser.title) { open(.openBrowser) }
    }

    private func open(_ descriptor: CommandDescriptor) {
        model.run(descriptor, ["pane": String(pane.rawValue)])
    }
}
