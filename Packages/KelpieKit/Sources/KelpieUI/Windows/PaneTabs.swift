import KelpieCore
import SwiftUI

struct PaneTabs: View {
    private static let space = "strip"

    let model: WorkspaceModel
    let pane: PaneID
    @State private var midpoints: [TerminalID: CGFloat] = [:]
    @State private var marker: Int?

    var body: some View {
        let strip = model.panes[pane]
        let tabs = strip?.tabs ?? []
        HStack(spacing: 2) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { slot, tab in
                if marker == slot { InsertionMarker() }
                TerminalTabButton(tab: tab, isSelected: tab.id == strip?.selected, isFocused: strip?.isFocused == true) {
                    model.run(.selectTerminal, ["terminal": String(tab.id.rawValue)])
                } close: {
                    model.run(.closeTerminal, ["terminal": String(tab.id.rawValue)])
                }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midX } action: { midpoints[tab.id] = $0 }
                .onDrag {
                    model.dragging = tab.id
                    return TerminalDrag(terminal: tab.id).provider
                }
            }
            if marker == tabs.count { InsertionMarker() }
            Button(CommandDescriptor.newTerminal.title, systemImage: "plus") {
                model.run(.newTerminal, ["pane": String(pane.rawValue)])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
        .coordinateSpace(.named(Self.space))
        .onDrop(of: [TerminalDrag.type], delegate: StripDrop(model: model, pane: pane, marker: $marker) { location in
            tabs.count { (midpoints[$0.id] ?? .infinity) < location.x }
        })
        .overlay(alignment: .bottom) { Divider() }
    }
}

private struct StripDrop: DropDelegate {
    let model: WorkspaceModel
    let pane: PaneID
    @Binding var marker: Int?
    let slot: (CGPoint) -> Int

    func dropUpdated(info: DropInfo) -> DropProposal? {
        marker = slot(info.location)
        return DropProposal(operation: .move)
    }

    func dropExited(info _: DropInfo) {
        marker = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let slot = slot(info.location)
        marker = nil
        guard let provider = info.itemProviders(for: [TerminalDrag.type]).first else { return false }
        _ = provider.loadDataRepresentation(forTypeIdentifier: TerminalDrag.type.identifier) { [model, pane] data, _ in
            Task { @MainActor in model.drop(data, into: pane, slot: slot) }
        }
        return true
    }
}

private struct InsertionMarker: View {
    var body: some View {
        Capsule().fill(Color.accentColor).frame(width: 2, height: 20)
    }
}

private struct TerminalTabButton: View {
    let tab: TerminalTab
    let isSelected: Bool
    let isFocused: Bool
    let select: () -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(CommandDescriptor.closeTerminal.title, systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .font(.caption2)
            Text(tab.title)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(tab.hasExited ? .secondary : .primary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: 200, alignment: .leading)
        .background(fill, in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onTapGesture(perform: select)
    }

    private var fill: Color {
        guard isSelected else { return .clear }
        return isFocused ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.08)
    }
}
