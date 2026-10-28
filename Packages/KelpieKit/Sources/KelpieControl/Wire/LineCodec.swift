import Foundation

public enum LineCodecError: Error, Equatable {
    case tooLong(bytes: Int)
    case malformed(String)
}

public enum LineCodec {
    public static let maxRequestBytes = 64 * 1024
    public static let maxResponseBytes = 64 * 1024 * 1024

    public static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var line = try encoder.encode(value)
        line.append(0x0A)
        return line
    }

    public static func decode<T: Decodable>(_ type: T.Type, from line: Data, maxBytes: Int) throws(LineCodecError) -> T {
        guard line.count <= maxBytes else { throw .tooLong(bytes: line.count) }
        do {
            return try JSONDecoder().decode(type, from: line)
        } catch {
            throw .malformed(String(describing: error))
        }
    }
}
