extension PaneNode: Codable {
    private enum Key: String, CodingKey {
        case pane, tabs, selected, split, ratio, first, second
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        if let id = try container.decodeIfPresent(PaneID.self, forKey: .pane) {
            let tabs = try container.decode([TerminalID].self, forKey: .tabs)
            self = try .pane(Pane(id: id, tabs: tabs, selected: container.decode(TerminalID.self, forKey: .selected)))
            return
        }
        self = try .split(
            container.decode(SplitDirection.self, forKey: .split),
            ratio: container.decode(Double.self, forKey: .ratio),
            first: container.decode(PaneNode.self, forKey: .first),
            second: container.decode(PaneNode.self, forKey: .second),
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        switch self {
        case let .pane(pane):
            try container.encode(pane.id, forKey: .pane)
            try container.encode(pane.tabs, forKey: .tabs)
            try container.encode(pane.selected, forKey: .selected)
        case let .split(direction, ratio, first, second):
            try container.encode(direction, forKey: .split)
            try container.encode(ratio, forKey: .ratio)
            try container.encode(first, forKey: .first)
            try container.encode(second, forKey: .second)
        }
    }
}
