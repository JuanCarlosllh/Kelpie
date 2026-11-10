import KelpieCore
import SwiftUI

struct ControlPanelRow: View {
    let waiting: Int

    var body: some View {
        HStack(spacing: 6) {
            Label(CommandDescriptor.showControlPanel.title, systemImage: "rectangle.3.group")
            if waiting > 0 {
                Spacer(minLength: 4)
                Text(waiting, format: .number)
                    .font(.caption.bold())
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.orange, in: .capsule)
                    .accessibilityLabel("\(waiting) waiting")
            }
        }
    }
}
