extension PaneLayout: Codable {
    private enum Key: String, CodingKey {
        case root, focused, zoomed
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        try self.init(
            root: container.decodeIfPresent(PaneNode.self, forKey: .root),
            focused: container.decodeIfPresent(PaneID.self, forKey: .focused),
            zoomed: container.decodeIfPresent(PaneID.self, forKey: .zoomed),
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encodeIfPresent(root, forKey: .root)
        try container.encodeIfPresent(focused, forKey: .focused)
        try container.encodeIfPresent(zoomed, forKey: .zoomed)
    }
}
