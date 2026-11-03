import SwiftUI

extension View {
    /// The pointing hand over a view that acts on a click, and the arrow again while it is disabled.
    func clickable() -> some View {
        modifier(ClickablePointer())
    }

    /// A clickable view that also shows a rounded fill under the pointer. The fill reaches `spread` past the frame, so the layout stays.
    func hoverHighlight(spread: CGFloat = 3, cornerRadius: CGFloat = 5) -> some View {
        modifier(HoverHighlight(spread: spread, cornerRadius: cornerRadius))
    }

    /// A clickable text that opens a web page, underlined under the pointer as a link is.
    func hoverUnderline() -> some View {
        modifier(HoverUnderline())
    }
}

private struct HoverUnderline: ViewModifier {
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .underline(isHovered && isEnabled)
            .onHover { isHovered = $0 }
            .clickable()
    }
}

private struct ClickablePointer: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.pointerStyle(isEnabled ? .link : nil)
    }
}

private struct HoverHighlight: ViewModifier {
    let spread: CGFloat
    let cornerRadius: CGFloat
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(isHovered && isEnabled ? 0.08 : 0))
                    .padding(-spread)
            }
            .onHover { isHovered = $0 }
            .clickable()
    }
}
