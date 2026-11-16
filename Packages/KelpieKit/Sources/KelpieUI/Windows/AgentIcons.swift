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

private struct RunningArc: NSViewRepresentable {
    let size: Double
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context _: Context) -> ArcView {
        ArcView()
    }

    func updateNSView(_ view: ArcView, context _: Context) {
        view.show(size: size, color: NSColor(color), spins: !reduceMotion)
    }
}

/// Core Animation turns the arc in the render server. A SwiftUI timeline made the window lay out its views on every frame.
private final class ArcView: NSView {
    private let arc = CAShapeLayer()
    private var color = NSColor.secondaryLabelColor
    private var inset = 0.0
    private var spins = false

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        arc.fillColor = nil
        arc.lineCap = .round
        arc.strokeEnd = 0.7
        layer?.addSublayer(arc)
    }

    required init?(coder _: NSCoder) {
        nil
    }

    func show(size: Double, color: NSColor, spins: Bool) {
        self.color = color
        self.spins = spins
        inset = size / 11
        arc.lineWidth = size / 5.5
        needsLayout = true
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arc.frame = bounds
        arc.path = CGPath(ellipseIn: bounds.insetBy(dx: inset, dy: inset), transform: nil)
        CATransaction.commit()
        spin()
    }

    override func updateLayer() {
        arc.strokeColor = color.cgColor
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        spin()
    }

    private func spin() {
        guard spins, window != nil else { return arc.removeAnimation(forKey: "spin") }
        guard arc.animation(forKey: "spin") == nil else { return }
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = 0
        turn.toValue = 2 * Double.pi
        turn.duration = 1
        turn.repeatCount = .infinity
        turn.isRemovedOnCompletion = false
        // Every arc reads its angle from the same clock, so two of them turn together.
        turn.timeOffset = CACurrentMediaTime().truncatingRemainder(dividingBy: 1)
        arc.add(turn, forKey: "spin")
    }
}
