public enum SocketPathError: Error, Equatable {
    case tooLong(bytes: Int)
}

public struct SocketPath: Sendable, Equatable {
    public static let maxBytes = 103
    public static let environmentKey = "KELPIE_SOCKET"

    public let value: String

    public init(_ value: String) throws(SocketPathError) {
        let bytes = value.utf8.count
        guard bytes <= Self.maxBytes else { throw .tooLong(bytes: bytes) }
        self.value = value
    }

    public static func resolve(environment: [String: String], home: String, variant: BuildVariant) throws(SocketPathError) -> SocketPath {
        if let override = environment[environmentKey], !override.isEmpty {
            return try SocketPath(override)
        }
        return try SocketPath("\(home)/Library/Application Support/Kelpie/control-\(variant.rawValue).sock")
    }
}
