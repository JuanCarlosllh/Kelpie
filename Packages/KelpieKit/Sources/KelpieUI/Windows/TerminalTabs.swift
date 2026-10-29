import KelpieCore
import SwiftUI

struct TerminalTabs: View {
    let model: WorkspaceModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(model.tabs) { tab in
                TerminalTabButton(tab: tab, isSelected: tab.id == model.selectedTab) {
                    model.run(.selectTerminal, ["terminal": String(tab.id.rawValue)])
                } close: {
                    model.run(.closeTerminal, ["terminal": String(tab.id.rawValue)])
                }
            }
            Button(CommandDescriptor.newTerminal.title, systemImage: "plus") {
                model.run(.newTerminal, [:])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

private struct TerminalTabButton: View {
    let tab: TerminalTab
    let isSelected: Bool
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
        .background(isSelected ? Color.accentColor.opacity(0.2) : .clear, in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onTapGesture(perform: select)
    }
}
