import KelpieCore
import SwiftUI

extension AgentState {
    var columnTitle: String {
        switch self {
        case .waiting: "Needs You"
        case .running: "Working"
        case .done: "Done"
        case .idle: "Idle"
        }
    }

    var columnFill: Color {
        self == .waiting ? Color.orange.opacity(0.12) : Color.primary.opacity(0.05)
    }
}

struct BoardColumnHeader: View {
    let state: AgentState
    let count: Int
    let rounded: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(state.columnTitle.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(state == .waiting ? AnyShapeStyle(.attention) : AnyShapeStyle(.secondary))
            Spacer()
            Text(count, format: .number)
                .font(.caption)
                .monospacedDigit()
                .padding(.horizontal, 7)
                .background(Color(nsColor: .controlBackgroundColor), in: .capsule)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minWidth: ControlPanelView.columnWidth, maxWidth: .infinity)
        .background(state.columnFill, in: UnevenRoundedRectangle(
            topLeadingRadius: 10, bottomLeadingRadius: rounded ? 10 : 0, bottomTrailingRadius: rounded ? 10 : 0, topTrailingRadius: 10,
        ))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct BoardColumnView<Card: View>: View {
    let column: BoardColumn
    let rounded: Bool
    @ViewBuilder let card: (BoardCard) -> Card

    var body: some View {
        VStack(spacing: 8) {
            if column.cards.isEmpty {
                Text(column.state == .waiting ? "Nobody is waiting" : "None")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            ForEach(column.cards) { card($0) }
        }
        .padding(8)
        .frame(minWidth: ControlPanelView.columnWidth, maxWidth: .infinity, minHeight: 64, alignment: .top)
        .background(column.state.columnFill, in: UnevenRoundedRectangle(
            topLeadingRadius: rounded ? 10 : 0, bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: rounded ? 10 : 0,
        ))
    }
}

extension WorkspaceModel {
    private static let projectColours: [Color] = [.blue, .purple, .teal, .pink, .indigo, .green, .mint, .brown, .cyan]

    /// Each project keeps its colour while the sidebar order holds, and the Scratchpad is grey.
    func projectColour(_ project: ProjectID?) -> Color {
        guard let project, let index = projects.firstIndex(where: { $0.id == project }) else { return .gray }
        return Self.projectColours[index % Self.projectColours.count]
    }
}
