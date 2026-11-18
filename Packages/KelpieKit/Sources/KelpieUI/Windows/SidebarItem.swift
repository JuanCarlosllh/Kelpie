import SwiftUI

struct SidebarItem<Content: View>: View {
    let isSelected: Bool
    let isEmphasized: Bool
    @ViewBuilder let content: Content

    var body: some View {
        content
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .foregroundStyle(isSelected && isEmphasized ? Color(nsColor: .alternateSelectedControlTextColor) : .primary)
            .background(fill, in: .rect(cornerRadius: 8, style: .continuous))
            .environment(\.backgroundProminence, isSelected && isEmphasized ? .increased : .standard)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var fill: Color {
        if isSelected {
            return Color(nsColor: isEmphasized ? .selectedContentBackgroundColor : .unemphasizedSelectedContentBackgroundColor)
        }
        return .clear
    }
}
