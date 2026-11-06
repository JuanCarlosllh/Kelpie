import SwiftUI

/// The disclosure row above each group of an inspector section, as Finder's Get Info draws its sections.
struct InspectorGroupHeader: View {
    let title: String
    let count: String?
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                Text(verbatim: title).font(.subheadline.weight(.semibold))
                Spacer()
                if let count { Text(verbatim: count).font(.caption).monospacedDigit() }
            }
            .foregroundStyle(.secondary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight(spread: 4)
        .help(isOpen ? "Hide \(title.lowercased())" : "Show \(title.lowercased())")
        .accessibilityLabel(title)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}
