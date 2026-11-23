import KelpieCore
import SwiftUI

struct TerminalTabButton: View {
    let model: WorkspaceModel
    let pane: PaneID
    let tab: TerminalTab
    let isSelected: Bool
    let isFocused: Bool
    let isHovered: Bool
    let showsSeparator: Bool
    let hasSiblings: Bool
    let selection: Namespace.ID
    let hover: (Bool) -> Void

    var body: some View {
        HStack(spacing: 6) {
            if let indicator = TabIndicator(tab) {
                TabIndicatorView(indicator: indicator)
            }
            Text(TabTitle.short(tab.title))
                .italic(tab.isPreview)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(tab.exitCode == nil ? .primary : .secondary)
            Spacer(minLength: 0)
            CloseTabButton { model.closeTab(tab.id) }
                .opacity(showsClose ? 1 : 0)
                .allowsHitTesting(showsClose)
        }
        .font(.callout)
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .frame(maxWidth: 200, alignment: .leading)
        .background { highlight }
        .background { MiddleClickArea { model.closeTab(tab.id) } }
        .overlay(alignment: .trailing) {
            Rectangle().fill(.separator).frame(width: 1, height: 14).offset(x: 1.5).opacity(showsSeparator ? 1 : 0)
        }
        .contentShape(.rect)
        .help(tab.title)
        .onHover(perform: hover)
        .onTapGesture { run(.selectTerminal) }
        .contextMenu { menu }
        .accessibilityActions {
            if let other = otherMode { Button("Show \(other.title)") { show(other) } }
        }
    }

    /// The mode a Claude Code tab can switch to, nil while Claude Code does not run there.
    private var otherMode: TabMode? {
        tab.mode.map { $0 == .conversation ? .terminal : .conversation }
    }

    private func show(_ mode: TabMode) {
        run(.showTabMode, ["view": mode.rawValue])
    }

    private var showsClose: Bool {
        isSelected || isHovered
    }

    @ViewBuilder private var highlight: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 6)
                .fill(isFocused ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.08))
                .matchedGeometryEffect(id: "selection", in: selection)
        } else if isHovered {
            RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05))
        }
    }

    @ViewBuilder private var menu: some View {
        if let other = otherMode {
            Button("Show \(other.title)") { show(other) }
            Divider()
        }
        Button(CommandDescriptor.closeTerminal.title) { model.closeTab(tab.id) }
        Button(CommandDescriptor.closeOtherTerminals.title) { model.closeOtherTabs(tab.id) }
            .disabled(!hasSiblings)
        Divider()
        Button("Move to New Pane on Right") { run(.splitPane, ["pane": String(pane.rawValue), "direction": Side.right.rawValue]) }
            .disabled(!hasSiblings)
        Button("Move to New Pane Below") { run(.splitPane, ["pane": String(pane.rawValue), "direction": Side.down.rawValue]) }
            .disabled(!hasSiblings)
    }

    private func run(_ descriptor: CommandDescriptor, _ arguments: [String: String] = [:]) {
        model.run(descriptor, arguments.merging(["terminal": String(tab.id.rawValue)]) { $1 })
    }
}

private struct CloseTabButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.caption2.weight(.semibold))
                .imageScale(.small)
                .frame(width: 16, height: 16)
                .background(Color.primary.opacity(isHovered ? 0.15 : 0), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel(CommandDescriptor.closeTerminal.title)
        .help(CommandDescriptor.closeTerminal.title)
        .onHover { isHovered = $0 }
    }
}
