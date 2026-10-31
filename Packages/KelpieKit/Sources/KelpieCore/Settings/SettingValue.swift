public enum SettingValue: Equatable, Sendable {
    case bool(Bool)
    case number(Double)
    case string(String)

    /// The form `settings.set` takes, and the form Ghostty reads. Whole numbers drop the decimal point.
    public var text: String {
        switch self {
        case let .bool(flag):
            String(flag)
        case let .number(number):
            if number.rounded() == number, let whole = Int(exactly: number) { String(whole) } else { String(number) }
        case let .string(text):
            text
        }
    }
}

extension SettingValue: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let flag = try? container.decode(Bool.self) {
            self = .bool(flag)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else {
            self = try .string(container.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .bool(flag): try container.encode(flag)
        case let .number(number): try container.encode(number)
        case let .string(text): try container.encode(text)
        }
    }
}
