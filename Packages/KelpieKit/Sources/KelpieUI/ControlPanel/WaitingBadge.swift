import KelpieCore
import SwiftUI

/// Agents and approvals that wait on the user. A click opens the Control Panel through the registry.
struct WaitingBadge: View {
    let model: WorkspaceModel
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 5) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(model.waitingBadge, format: .number)
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(.orange, in: .capsule)
            .padding(.horizontal, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("\(summary). Click to open the Control Panel.")
        .accessibilityLabel(summary)
        .accessibilityHint("Opens the Control Panel")
    }

    private var summary: String {
        model.waitingBadge == 1 ? "1 thing waits on you" : "\(model.waitingBadge) things wait on you"
    }
}
