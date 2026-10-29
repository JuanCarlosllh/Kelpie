import CoreGraphics

public enum FocusTarget: Equatable, Sendable {
    case side(Side)
    case previous, next
}

public struct SplitDivider: Equatable, Sendable {
    /// A pane that touches the divider from the first side, so `pane.resize` can address it.
    public let pane: PaneID
    public let direction: SplitDirection
    public let line: CGRect
    public let container: CGRect

    public init(pane: PaneID, direction: SplitDirection, line: CGRect, container: CGRect) {
        self.pane = pane
        self.direction = direction
        self.line = line
        self.container = container
    }
}

public extension SplitDivider {
    /// The edge of `pane` that holds this divider.
    var side: Side {
        direction == .right ? .right : .down
    }

    func ratio(at point: CGPoint) -> Double {
        switch direction {
        case .right: (point.x - container.minX - line.width / 2) / max(container.width - line.width, 1)
        case .down: (point.y - container.minY - line.height / 2) / max(container.height - line.height, 1)
        }
    }
}

public struct PaneFrames: Equatable, Sendable {
    public var panes: [PaneID: CGRect] = [:]
    public var dividers: [SplitDivider] = []
}

public extension PaneLayout {
    static let gap = 9.0
    static let ratioRange = 0.1 ... 0.9

    /// Rects use a top-left origin and are not rounded.
    func frames(in bounds: CGRect, gap: Double = gap) -> PaneFrames {
        if let zoomed { return PaneFrames(panes: [zoomed: bounds]) }
        var frames = PaneFrames()
        root?.tile(in: bounds, gap: gap, into: &frames)
        return frames
    }

    static func dropZone(at point: CGPoint, in rect: CGRect) -> Side? {
        guard rect.width > 0, rect.height > 0 else { return nil }
        let across = (point.x - rect.minX) / rect.width, down = (point.y - rect.minY) / rect.height
        let edges: [(side: Side, distance: Double)] = [(.left, across), (.right, 1 - across), (.up, down), (.down, 1 - down)]
        guard let nearest = edges.min(by: { $0.distance < $1.distance }), nearest.distance < 0.25 else { return nil }
        return nearest.side
    }

    mutating func focus(_ target: FocusTarget) {
        guard let focused, let next = neighbour(of: focused, target) else { return }
        moveFocus(to: next)
    }

    mutating func resize(_ pane: PaneID?, toward side: Side, points: Double, in bounds: CGRect) throws(CommandError) {
        let target = try existing(pane ?? focused)
        let sign = side.comesFirst ? -1.0 : 1.0
        let step = { (ratio: Double, extent: Double) in ratio + sign * points / max(extent, 1) }
        for edge in [side, side.opposite] {
            if let node = root?.adjusting(target, edge: edge, in: bounds, change: step) {
                replaceRoot(node)
                return
            }
        }
    }

    mutating func resize(_ pane: PaneID?, toward side: Side, ratio: Double) throws(CommandError) {
        let target = try existing(pane ?? focused)
        guard let node = root?.adjusting(target, edge: side, in: .zero, change: { _, _ in ratio }) else {
            throw .invalidArguments("pane \(target.rawValue) has no divider at its \(side.edge)")
        }
        replaceRoot(node)
    }

    private func neighbour(of pane: PaneID, _ target: FocusTarget) -> PaneID? {
        let order = panes.map(\.id)
        guard let index = order.firstIndex(of: pane) else { return nil }
        switch target {
        case .previous:
            return order[(index + order.count - 1) % order.count]
        case .next:
            return order[(index + 1) % order.count]
        case let .side(side):
            var tiles = PaneFrames()
            root?.tile(in: CGRect(x: 0, y: 0, width: 1, height: 1), gap: 0, into: &tiles)
            guard let origin = tiles.panes[pane] else { return nil }
            return tiles.panes
                .filter { side.holds($0.value, beside: origin) }
                .min { origin.cornerDistance(to: $0.value) < origin.cornerDistance(to: $1.value) }?
                .key
        }
    }
}

extension Side {
    var edge: String {
        switch self {
        case .left, .right: rawValue
        case .up: "top"
        case .down: "bottom"
        }
    }

    var opposite: Side {
        switch self {
        case .left: .right
        case .right: .left
        case .up: .down
        case .down: .up
        }
    }

    func holds(_ rect: CGRect, beside origin: CGRect) -> Bool {
        let tolerance = 1e-9
        return switch self {
        case .left: rect.maxX <= origin.minX + tolerance
        case .right: rect.minX >= origin.maxX - tolerance
        case .up: rect.maxY <= origin.minY + tolerance
        case .down: rect.minY >= origin.maxY - tolerance
        }
    }
}

private extension CGRect {
    func cornerDistance(to other: CGRect) -> Double {
        hypot(other.minX - minX, other.minY - minY)
    }
}

extension PaneNode {
    func tile(in rect: CGRect, gap: Double, into frames: inout PaneFrames) {
        switch self {
        case let .pane(pane):
            frames.panes[pane.id] = rect
        case let .split(direction, ratio, first, second):
            let parts = Self.parts(of: rect, direction: direction, ratio: ratio, gap: gap)
            frames.dividers.append(SplitDivider(pane: first.edgePane(along: direction), direction: direction, line: parts.line, container: rect))
            first.tile(in: parts.first, gap: gap, into: &frames)
            second.tile(in: parts.second, gap: gap, into: &frames)
        }
    }

    /// Changes the ratio of the deepest split whose divider lies on `edge` of the pane.
    /// The change gets the old ratio and the extent of the split. Nil means no such divider.
    func adjusting(_ id: PaneID, edge: Side, in rect: CGRect, change: (Double, Double) -> Double) -> PaneNode? {
        guard case let .split(direction, ratio, first, second) = self else { return nil }
        let parts = Self.parts(of: rect, direction: direction, ratio: ratio, gap: PaneLayout.gap)
        let inFirst = first.panes.contains { $0.id == id }
        guard inFirst || second.panes.contains(where: { $0.id == id }) else { return nil }
        if inFirst, let deeper = first.adjusting(id, edge: edge, in: parts.first, change: change) {
            return .split(direction, ratio: ratio, first: deeper, second: second)
        }
        if !inFirst, let deeper = second.adjusting(id, edge: edge, in: parts.second, change: change) {
            return .split(direction, ratio: ratio, first: first, second: deeper)
        }
        guard edge.direction == direction, inFirst != edge.comesFirst else { return nil }
        let extent = (direction == .right ? rect.width : rect.height) - PaneLayout.gap
        let clamped = min(max(change(ratio, extent), PaneLayout.ratioRange.lowerBound), PaneLayout.ratioRange.upperBound)
        return .split(direction, ratio: clamped, first: first, second: second)
    }

    private func edgePane(along direction: SplitDirection) -> PaneID {
        switch self {
        case let .pane(pane): pane.id
        case let .split(own, _, first, second): (own == direction ? second : first).edgePane(along: direction)
        }
    }

    private struct Parts {
        let first: CGRect
        let line: CGRect
        let second: CGRect
    }

    private static func parts(of rect: CGRect, direction: SplitDirection, ratio: Double, gap: Double) -> Parts {
        switch direction {
        case .right:
            let available = max(rect.width - gap, 0), size = available * ratio
            return Parts(
                first: CGRect(x: rect.minX, y: rect.minY, width: size, height: rect.height),
                line: CGRect(x: rect.minX + size, y: rect.minY, width: gap, height: rect.height),
                second: CGRect(x: rect.minX + size + gap, y: rect.minY, width: available - size, height: rect.height),
            )
        case .down:
            let available = max(rect.height - gap, 0), size = available * ratio
            return Parts(
                first: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: size),
                line: CGRect(x: rect.minX, y: rect.minY + size, width: rect.width, height: gap),
                second: CGRect(x: rect.minX, y: rect.minY + size + gap, width: rect.width, height: available - size),
            )
        }
    }
}
