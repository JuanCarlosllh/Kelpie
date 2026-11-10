import Foundation
import KelpieCore

public enum SessionFrame: Equatable, Sendable {
    case hello(version: UInt16, role: Role, cols: UInt16, rows: UInt16)
    case input([UInt8])
    case resize(cols: UInt16, rows: UInt16)
    case output([UInt8])
    case exited(Int32)
    case end
    case report(AgentReport)
    case agent(AgentStatus?)
    case foreground(String?)
    case answer(AgentAnswer)
    case steer(AgentSteer)

    public enum Role: UInt8, Sendable {
        case relay = 1
        case control = 2
        case reporter = 3
    }

    public static let version: UInt16 = 1
    public static let maxPayload = 1 << 20
}

public enum SessionFrameError: Error, Equatable, Sendable {
    case tooLong(bytes: Int)
    case version(UInt16)
    case malformed(type: UInt8)
}

public extension SessionFrame {
    var encoded: [UInt8] {
        let (type, payload): (UInt8, [UInt8]) = switch self {
        case let .hello(version, role, cols, rows):
            (1, version.bigEndianBytes + [role.rawValue] + cols.bigEndianBytes + rows.bigEndianBytes)
        case let .input(bytes): (2, bytes)
        case let .resize(cols, rows): (3, cols.bigEndianBytes + rows.bigEndianBytes)
        case let .output(bytes): (4, bytes)
        case let .exited(status): (5, status.bigEndianBytes)
        case .end: (6, [])
        case let .report(report): (7, Self.json(report))
        case let .agent(status): (8, status.map(Self.json) ?? [])
        case let .foreground(name): (9, name.map { Array($0.utf8) } ?? [])
        case let .answer(answer): (10, Self.json(answer))
        case let .steer(steer): (11, Self.json(steer))
        }
        return [type] + UInt32(payload.count).bigEndianBytes + payload
    }

    private static func json(_ value: some Encodable) -> [UInt8] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .secondsSince1970
        return (try? encoder.encode(value)).map(Array.init) ?? []
    }
}

public struct SessionFrameDecoder: Sendable {
    private static let headerSize = 5
    private var buffer: [UInt8] = []
    private var start = 0

    public init() {}

    public mutating func feed(_ bytes: some Collection<UInt8>) throws(SessionFrameError) -> [SessionFrame] {
        buffer.append(contentsOf: bytes)
        var frames: [SessionFrame] = []
        while buffer.count - start >= Self.headerSize {
            let length = Int(UInt32(bigEndian: buffer, at: start + 1))
            guard length <= SessionFrame.maxPayload else { throw .tooLong(bytes: length) }
            let end = start + Self.headerSize + length
            guard buffer.count >= end else { break }
            let type = buffer[start]
            let payload = Array(buffer[(start + Self.headerSize) ..< end])
            start = end
            if let frame = try Self.frame(type: type, payload: payload) {
                frames.append(frame)
            }
        }
        buffer.removeSubrange(0 ..< start)
        start = 0
        return frames
    }

    private static func frame(type: UInt8, payload: [UInt8]) throws(SessionFrameError) -> SessionFrame? {
        switch type {
        case 1:
            try hello(payload)
        case 2:
            .input(payload)
        case 3:
            try fixed(type, payload, size: 4) { .resize(cols: UInt16(bigEndian: $0, at: 0), rows: UInt16(bigEndian: $0, at: 2)) }
        case 4:
            .output(payload)
        case 5:
            try fixed(type, payload, size: 4) { .exited(Int32(bitPattern: UInt32(bigEndian: $0, at: 0))) }
        case 6:
            try fixed(type, payload, size: 0) { _ in .end }
        case 7, 8, 10, 11:
            try agentFrame(type: type, payload: payload)
        case 9:
            try foreground(payload)
        default:
            nil
        }
    }

    private static func agentFrame(type: UInt8, payload: [UInt8]) throws(SessionFrameError) -> SessionFrame {
        switch type {
        case 7: try .report(json(AgentReport.self, payload, type: type))
        case 8: try .agent(payload.isEmpty ? nil : json(AgentStatus.self, payload, type: type))
        case 10: try .answer(json(AgentAnswer.self, payload, type: type))
        default: try .steer(json(AgentSteer.self, payload, type: type))
        }
    }

    private static func fixed(
        _ type: UInt8,
        _ payload: [UInt8],
        size: Int,
        make: ([UInt8]) -> SessionFrame,
    ) throws(SessionFrameError) -> SessionFrame {
        guard payload.count == size else { throw .malformed(type: type) }
        return make(payload)
    }

    private static func json<T: Decodable>(_: T.Type, _ payload: [UInt8], type: UInt8) throws(SessionFrameError) -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        do {
            return try decoder.decode(T.self, from: Data(payload))
        } catch {
            throw .malformed(type: type)
        }
    }

    private static func foreground(_ payload: [UInt8]) throws(SessionFrameError) -> SessionFrame {
        guard !payload.isEmpty else { return .foreground(nil) }
        guard let name = String(bytes: payload, encoding: .utf8) else { throw .malformed(type: 9) }
        return .foreground(name)
    }

    private static func hello(_ payload: [UInt8]) throws(SessionFrameError) -> SessionFrame {
        guard payload.count == 7 else { throw .malformed(type: 1) }
        let version = UInt16(bigEndian: payload, at: 0)
        guard version == SessionFrame.version else { throw .version(version) }
        guard let role = SessionFrame.Role(rawValue: payload[2]) else { throw .malformed(type: 1) }
        return .hello(version: version, role: role, cols: UInt16(bigEndian: payload, at: 3), rows: UInt16(bigEndian: payload, at: 5))
    }
}

private extension FixedWidthInteger {
    var bigEndianBytes: [UInt8] {
        withUnsafeBytes(of: bigEndian, Array.init)
    }

    init(bigEndian bytes: [UInt8], at offset: Int) {
        self = bytes[offset ..< offset + Self.bitWidth / 8].reduce(0) { $0 << 8 | Self($1) }
    }
}
