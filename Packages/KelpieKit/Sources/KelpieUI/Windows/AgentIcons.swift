import KelpieCore
import SwiftUI

enum TabIndicator: Equatable {
    case exited(success: Bool)
    case agent(AgentState)
    case running(String)
    case edited
    case activity
    case symbol(String)

    /// A program that exited has no agent any more, and an agent state says more than an unseen bell.
    init?(_ tab: TerminalTab) {
        if let code = tab.exitCode {
            self = .exited(success: code == 0)
        } else if let state = tab.agent {
            self = .agent(state)
        } else if let program = tab.foreground {
            self = .running(program)
        } else if tab.isEdited {
            self = .edited
        } else if tab.hasActivity {
            self = .activity
        } else if let symbol = tab.symbol {
            self = .symbol(symbol)
        } else {
            return nil
        }
    }
}

extension AgentState {
    var spokenName: String {
        switch self {
        case .idle: "Idle"
        case .done: "Done"
        case .running: "Running"
        case .waiting: "Waiting for input"
        }
    }
}

struct TabIndicatorView: View {
    let indicator: TabIndicator

    var body: some View {
        switch indicator {
        case let .agent(state): AgentStateIcon(state: state)
        case let .running(program): ProgramIcon(program: program)
        case let .exited(success): dot(success ? .secondary : .red)
        case .edited: dot(.primary)
        case .activity: dot(.accentColor)
        case let .symbol(name): Image(systemName: name).imageScale(.small).foregroundStyle(.secondary)
        }
    }

    private func dot(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 6, height: 6)
    }
}

struct AgentStateIcon: View {
    let state: AgentState
    var size = 11.0

    var body: some View {
        icon
            .frame(width: size, height: size)
            .accessibilityElement()
            .accessibilityLabel(state.spokenName)
    }

    @ViewBuilder private var icon: some View {
        switch state {
        case .running: RunningArc(size: size, color: .yellow)
        case .waiting: symbol("exclamationmark.circle.fill", .orange)
        case .done: symbol("checkmark.circle", .green)
        case .idle: symbol("circle", .secondary)
        }
    }

    private func symbol(_ name: String, _ style: some ShapeStyle) -> some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(style)
    }
}

struct ProgramIcon: View {
    let program: String
    var size = 11.0

    var body: some View {
        RunningArc(size: size, color: .secondary)
            .frame(width: size, height: size)
            .accessibilityElement()
            .accessibilityLabel("Running \(program)")
    }
}

private struct RunningArc: View {
    let size: Double
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(color, style: StrokeStyle(lineWidth: size / 5.5, lineCap: .round))
                .rotationEffect(.degrees(reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360))
                .padding(size / 11)
        }
    }
}
