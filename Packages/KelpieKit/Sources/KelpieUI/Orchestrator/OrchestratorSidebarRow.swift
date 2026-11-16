import KelpieCore
import SwiftUI

/// The sidebar's Orchestrator row, which shows the mode at a glance: the orchestrator's state, its workers and those that need the user.
struct OrchestratorSidebarRow: View {
    let header: OrchestratorHeader
    @Environment(\.backgroundProminence) private var prominence

    /// On the selected row the fill is already indigo, so the marks take the row's foreground.
    private var ink: Color {
        prominence == .increased ? .white.opacity(0.3) : .orchestrator
    }

    var body: some View {
        HStack(spacing: 6) {
            Label {
                Text("Orchestrator")
            } icon: {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .foregroundStyle(prominence == .increased ? AnyShapeStyle(.foreground) : AnyShapeStyle(Color.orchestrator))
            }
            Spacer(minLength: 4)
            if let agent = header.agent { AgentStateIcon(state: agent) }
            if header.workers > 0 { count(header.workers, fill: ink, spoken: "\(header.workers) workers") }
            if header.needsYou > 0 { count(header.needsYou, fill: .orange, spoken: "\(header.needsYou) need you") }
        }
    }

    private func count(_ number: Int, fill: Color, spoken: String) -> some View {
        Text(number, format: .number)
            .font(.caption.bold())
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(fill, in: .capsule)
            .accessibilityLabel(spoken)
    }
}
