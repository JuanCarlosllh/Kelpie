public indirect enum PaneNode: Equatable, Sendable {
    case pane(Pane)
    case split(SplitDirection, ratio: Double, first: PaneNode, second: PaneNode)

    public var panes: [Pane] {
        switch self {
        case let .pane(pane): [pane]
        case let .split(_, _, first, second): first.panes + second.panes
        }
    }

    var isSplit: Bool {
        if case .split = self { true } else { false }
    }

    func replacing(_ id: PaneID, with transform: (Pane) -> PaneNode) -> PaneNode {
        switch self {
        case let .pane(pane):
            pane.id == id ? transform(pane) : self
        case let .split(direction, ratio, first, second):
            .split(direction, ratio: ratio, first: first.replacing(id, with: transform), second: second.replacing(id, with: transform))
        }
    }

    func updating(_ id: PaneID, _ body: (inout Pane) -> Void) -> PaneNode {
        replacing(id) { pane in
            var pane = pane
            body(&pane)
            return .pane(pane)
        }
    }

    /// The heir is the pane of the sibling that sat nearest to the removed pane.
    func removing(_ id: PaneID) -> (node: PaneNode?, heir: PaneID?) {
        switch self {
        case let .pane(pane):
            return pane.id == id ? (nil, nil) : (self, nil)
        case let .split(direction, ratio, first, second):
            let (newFirst, firstHeir) = first.removing(id)
            guard let newFirst else { return (second, second.panes.first?.id) }
            let (newSecond, secondHeir) = second.removing(id)
            guard let newSecond else { return (first, first.panes.last?.id) }
            return (.split(direction, ratio: ratio, first: newFirst, second: newSecond), firstHeir ?? secondHeir)
        }
    }

    func equalized() -> PaneNode {
        guard case let .split(direction, _, first, second) = self else { return self }
        let firstWeight = first.weight(along: direction), secondWeight = second.weight(along: direction)
        return .split(
            direction,
            ratio: Double(firstWeight) / Double(firstWeight + secondWeight),
            first: first.equalized(),
            second: second.equalized(),
        )
    }

    private func weight(along direction: SplitDirection) -> Int {
        guard case let .split(own, _, first, second) = self, own == direction else { return 1 }
        return first.weight(along: direction) + second.weight(along: direction)
    }
}
