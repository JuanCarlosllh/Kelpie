import KelpieCore
import SwiftUI

/// The board over the terminals. The terminals stay in the window behind it, so their surfaces keep running.
struct ControlPanelView: View {
    static let columnWidth = 230.0
    static let gap = 10.0
    static let boardWidth = columnWidth * 4 + gap * 3

    /// A board as wide as the view overflows by the vertical scroll bar when a mouse makes the bars take room.
    static func scrollsSideways(in width: Double) -> Bool {
        width - NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) < boardWidth
    }

    let model: WorkspaceModel
    @State private var selection: TerminalID?
    @State private var filterFocus = 0
    @FocusState private var isFocused: Bool
    @Namespace private var cards
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let board = model.controlPanel
        let lanes = board.shownLanes
        VStack(alignment: .leading, spacing: 14) {
            ControlPanelHeader(model: model, counts: AgentBoard.counts(of: lanes))
            ControlPanelToolbar(model: model, board: board, focusRequest: filterFocus) { isFocused = true }
            if !board.filter.query.isEmpty, lanes.allSatisfy({ $0.columns.allSatisfy(\.cards.isEmpty) }) {
                ContentUnavailableView.search(text: board.filter.query)
            } else {
                GeometryReader { proxy in
                    ScrollView(Self.scrollsSideways(in: proxy.size.width) ? [.horizontal, .vertical] : .vertical) {
                        grid(lanes, grouped: board.lanes == .project)
                            .frame(minWidth: Self.boardWidth, alignment: .topLeading)
                    }
                    .defaultScrollAnchor(.topLeading)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in
            selection = AgentBoard.step(press.key.boardStep, from: selection, in: lanes)
            return .handled
        }
        .onKeyPress(.return) {
            guard let selection, lanes.contains(where: { $0.columns.contains { $0.cards.contains { $0.id == selection } } }) else { return .ignored }
            model.selectAgent(selection)
            return .handled
        }
        .onKeyPress(characters: .decimalDigits, phases: .down) { press in
            guard let option = Int(press.characters), let card = lanes.flatMap(\.columns).flatMap(\.cards).first(where: { $0.id == selection }),
                  card.state == .waiting, card.detail.choices?.labels.indices.contains(option - 1) == true
            else { return .ignored }
            model.answerAgent(card.id, option: option)
            return .handled
        }
        .onKeyPress(.escape) {
            model.run(.selectSpace, ["space": model.selected.argument])
            return .handled
        }
        .onKeyPress(KeyEquivalent("f"), phases: .down) { press in
            guard press.modifiers == .command else { return .ignored }
            filterFocus += 1
            return .handled
        }
        .onChange(of: model.controlPanelFocusRequested, initial: true) { _, requested in
            guard requested else { return }
            model.controlPanelFocusRequested = false
            isFocused = true
            if selection == nil { selection = AgentBoard.step(.down, from: nil, in: lanes) }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: placement(of: lanes))
    }

    private func grid(_ lanes: [BoardLane], grouped: Bool) -> some View {
        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
            Section {
                ForEach(lanes) { lane in
                    if grouped { LaneTitle(lane: lane, colour: model.projectColour(lane.project)) }
                    HStack(alignment: .top, spacing: Self.gap) {
                        ForEach(lane.columns, id: \.state) { column in
                            BoardColumnView(column: column, rounded: grouped) { card in
                                AgentCardView(
                                    card: card,
                                    colour: model.projectColour(card.project),
                                    activity: model.controlPanel.activity,
                                    isSelected: isFocused && selection == card.id,
                                    model: model,
                                )
                                .matchedGeometryEffect(id: card.id, in: cards)
                            }
                        }
                    }
                }
            } header: {
                HStack(spacing: Self.gap) {
                    ForEach(AgentBoard.states, id: \.self) { state in
                        BoardColumnHeader(state: state, count: AgentBoard.counts(of: lanes)[state] ?? 0, rounded: grouped)
                    }
                }
                .background(Color(nsColor: .windowBackgroundColor))
            }
        }
    }

    /// The order of cards in each column, so the board animates only when a card moves.
    private func placement(of lanes: [BoardLane]) -> [[TerminalID]] {
        lanes.flatMap(\.columns).map { $0.cards.map(\.terminal) }
    }
}

private extension KeyEquivalent {
    var boardStep: BoardStep {
        switch self {
        case .upArrow: .up
        case .leftArrow: .left
        case .rightArrow: .right
        default: .down
        }
    }
}

private struct ControlPanelHeader: View {
    let model: WorkspaceModel
    let counts: [AgentState: Int]

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Agents")
                    .font(.title2.bold())
                summary
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer()
            Picker("Swimlanes", selection: Binding(
                get: { model.controlPanel.lanes },
                set: { model.run(.groupControlPanel, ["by": $0.rawValue]) },
            )) {
                Text("No Swimlanes").tag(BoardLanes.none)
                Text("By Project").tag(BoardLanes.project)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }

    private var summary: Text {
        let text = AgentBoard.summary(of: counts)
        let waiting = counts[.waiting] ?? 0
        guard waiting > 0, let split = text.range(of: " · ") else { return Text(text) }
        return Text("\(Text(text[..<split.lowerBound]).foregroundStyle(.attention).bold())\(text[split.lowerBound...])")
    }
}

private struct ControlPanelToolbar: View {
    let model: WorkspaceModel
    let board: ControlPanelBoard
    let focusRequest: Int
    let leave: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            FilterField(
                placeholder: "Filter by agent, branch, project or issue", text: board.filter.query,
                onChange: { text in if text != board.filter.query { model.run(.filterControlPanel, ["text": text]) } },
                onDown: leave, onLeave: leave, focusRequest: focusRequest,
            )
            .frame(maxWidth: 260)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(board.projects, id: \.id) { project in
                        ProjectToggle(
                            name: project.name,
                            colour: model.projectColour(project.id),
                            isOn: !board.filter.hidden.contains(project.id),
                        ) { toggle(project.id) }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }

    private func toggle(_ project: ProjectID) {
        var hidden = board.filter.hidden
        if hidden.remove(project) == nil { hidden.insert(project) }
        model.run(.filterControlPanel, ["hidden": hidden.map { String($0.rawValue) }.sorted().joined(separator: ",")])
    }
}

private struct ProjectToggle: View {
    let name: String
    let colour: Color
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 6) {
                Circle().fill(colour).frame(width: 8, height: 8)
                Text(name)
            }
            .font(.caption)
            .foregroundStyle(isOn ? .primary : .secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color(nsColor: .controlBackgroundColor), in: .capsule)
            .overlay(Capsule().strokeBorder(isOn ? Color.primary.opacity(0.6) : Color.primary.opacity(0.15)))
            .opacity(isOn ? 1 : 0.7)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(isOn ? "Shown" : "Hidden")
        .help(isOn ? "Hide the agents of \(name)" : "Show the agents of \(name)")
    }
}

private struct LaneTitle: View {
    let lane: BoardLane
    let colour: Color

    var body: some View {
        HStack(spacing: 8) {
            if lane.isOrchestrator {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            } else {
                Circle().fill(colour).frame(width: 9, height: 9)
            }
            Text(lane.name)
                .font(.callout.weight(.semibold))
            Text(lane.count == 1 ? "1 agent" : "\(lane.count) agents")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
