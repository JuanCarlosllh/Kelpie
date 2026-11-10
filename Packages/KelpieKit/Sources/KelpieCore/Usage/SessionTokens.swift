/// The model of the latest reply of one agent session, and the tokens of all its replies.
public struct SessionTokens: Equatable, Sendable {
    public let model: String
    public let tokens: Int

    public init(model: String, tokens: Int) {
        self.model = model
        self.tokens = tokens
    }
}

public protocol SessionTokenReading: Sendable {
    /// Sessions whose file is not found, or holds no reply yet, are left out.
    func tokens(of sessions: Set<String>) async -> [String: SessionTokens]
}
