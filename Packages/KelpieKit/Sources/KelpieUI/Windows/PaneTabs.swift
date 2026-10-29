import KelpieCore
import SwiftUI

struct PaneTabs: View {
    let model: WorkspaceModel
    let pane: PaneID

    var body: some View {
        let strip = model.panes[pane]
        HStack(spacing: 2) {
            ForEach(strip?.tabs ?? []) { tab in
                TerminalTabButton(tab: tab, isSelected: tab.id == strip?.selected, isFocused: strip?.isFocused == true) {
                    model.run(.selectTerminal, ["terminal": String(tab.id.rawValue)])
                } close: {
                    model.run(.closeTerminal, ["terminal": String(tab.id.rawValue)])
                }
            }
            Button(CommandDescriptor.newTerminal.title, systemImage: "plus") {
                model.run(.newTerminal, ["pane": String(pane.rawValue)])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottom) { Divider() }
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
