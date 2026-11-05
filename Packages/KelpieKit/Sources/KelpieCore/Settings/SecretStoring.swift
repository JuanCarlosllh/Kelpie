public enum SecretError: Error, Equatable, Sendable, CustomStringConvertible {
    case denied
    case cancelled
    case failed(Int32)

    public var description: String {
        switch self {
        case .denied: "the Keychain refused Kelpie access to the token"
        case .cancelled: "the Keychain prompt was cancelled"
        case let .failed(status): "the Keychain failed with status \(status), see scripts/logs.sh"
        }
    }
}

public protocol SecretStoring: Sendable {
    /// May show a Keychain prompt, so it never runs on the caller's thread.
    func read(_ account: String) async throws(SecretError) -> String?
    /// Reads attributes only, which never prompts.
    func contains(_ account: String) -> Bool
    func save(_ secret: String, for account: String) throws(SecretError)
    func delete(_ account: String) throws(SecretError)
}
