import SwiftUI

extension View {
    /// The pointing hand, which the HIG keeps for links, over a view that opens a web page. Disabled, it shows the arrow.
    func linkPointer() -> some View {
        modifier(LinkPointer())
    }

    /// A rounded fill under the pointer. The fill reaches `spread` past the frame, so the layout stays.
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
            .linkPointer()
    }
}

private struct LinkPointer: ViewModifier {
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
    }
}
