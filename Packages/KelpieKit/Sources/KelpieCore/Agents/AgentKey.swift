/// What one chunk of input from a tab means to its agent. Focus reports, arrows and pastes mean nothing.
enum AgentKey: Equatable {
    case interrupt
    case answer

    init?(_ bytes: [UInt8]) {
        if bytes == [0x1B] || bytes == [0x03] {
            self = .interrupt
        } else if bytes.first != 0x1B {
            guard bytes.contains(where: { $0 == 0x0D || (0x20 ... 0x7E).contains($0) }) else { return nil }
            self = .answer
        } else if let key = Self.encoded(bytes) {
            self = key
        } else {
            return nil
        }
    }

    /// Agents turn on the kitty keyboard form `CSI code ; mods[:event] u` or the xterm form `CSI 27 ; mods ; code ~`.
    private static func encoded(_ bytes: [UInt8]) -> AgentKey? {
        guard bytes.count > 3, bytes[1] == UInt8(ascii: "["), let final = bytes.last,
              let body = String(bytes: bytes[2 ..< bytes.count - 1], encoding: .ascii),
              body.allSatisfy({ $0.isNumber || $0 == ";" || $0 == ":" })
        else { return nil }
        let fields = body.split(separator: ";", omittingEmptySubsequences: false).map { field in
            field.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        }
        switch final {
        case UInt8(ascii: "u"):
            guard fields.count <= 2, let code = fields[0].first ?? nil else { return nil }
            let modifiers = fields.count == 2 ? (fields[1].first ?? nil) ?? 1 : 1
            let event = fields.count == 2 && fields[1].count > 1 ? fields[1][1] ?? 1 : 1
            return event == 3 ? nil : key(code: code, modifiers: modifiers)
        case UInt8(ascii: "~"):
            guard fields.count == 3, fields[0].first == 27, let modifiers = fields[1].first ?? nil, let code = fields[2].first ?? nil else { return nil }
            return key(code: code, modifiers: modifiers)
        default:
            return nil
        }
    }

    private static func key(code: Int, modifiers: Int) -> AgentKey? {
        switch (code, modifiers) {
        case (27, 1), (99, 5): .interrupt
        case (13, 1), (32 ... 126, 1): .answer
        default: nil
        }
    }
}
