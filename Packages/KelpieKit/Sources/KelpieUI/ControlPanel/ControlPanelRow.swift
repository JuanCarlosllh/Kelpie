import KelpieCore
import SwiftUI

struct ControlPanelRow: View {
    let waiting: Int

    var body: some View {
        HStack(spacing: 6) {
            Label {
                SearchHighlightedText(CommandDescriptor.showControlPanel.title)
            } icon: {
                Image(systemName: "rectangle.3.group")
            }
            if waiting > 0 {
                Spacer(minLength: 4)
                Text(waiting, format: .number)
                    .font(.caption.bold())
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .attentionBadge()
                    .accessibilityLabel("\(waiting) waiting")
            }
        }
    }
}
