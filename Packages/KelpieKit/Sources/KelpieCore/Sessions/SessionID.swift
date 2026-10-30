public struct SessionID: RawRepresentable, Hashable, Codable, Sendable {
    public static let length = 12

    public let rawValue: String

    /// Only lowercase hex of the fixed length, so an ID is safe as a file name and in argv.
    public init?(rawValue: String) {
        guard rawValue.count == Self.length, rawValue.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { return nil }
        self.rawValue = rawValue
    }

    public static func random() -> SessionID {
        let hex = (0 ..< length / 2).map { _ in
            let byte = String(UInt8.random(in: .min ... .max), radix: 16)
            return byte.count == 1 ? "0" + byte : byte
        }
        guard let id = SessionID(rawValue: hex.joined()) else { preconditionFailure("random hex is a valid session ID") }
        return id
    }
}
