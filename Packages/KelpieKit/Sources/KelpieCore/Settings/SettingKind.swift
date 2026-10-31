public struct SettingChoice: Equatable, Sendable {
    public let value: String
    public let title: String

    public init(_ value: String, _ title: String) {
        self.value = value
        self.title = title
    }
}

public enum SettingKind: Equatable, Sendable {
    case toggle
    case number(ClosedRange<Double>, step: Double, unit: String)
    case choice([SettingChoice])
    case text
    case fontFamily

    public func accepts(_ value: SettingValue) -> Bool {
        switch (self, value) {
        case (.toggle, .bool): true
        case let (.number(range, step, _), .number(number)): range.contains(number) && number.truncatingRemainder(dividingBy: step) == 0
        case let (.choice(choices), .string(text)): choices.contains { $0.value == text }
        case let (.text, .string(text)), let (.fontFamily, .string(text)): Self.isPlainName(text)
        default: false
        }
    }

    func parse(_ text: String, key: SettingKey) throws(CommandError) -> SettingValue {
        let value: SettingValue? = switch self {
        case .toggle: Bool(text).map(SettingValue.bool)
        case .number: Double(text).map(SettingValue.number)
        case .choice, .text, .fontFamily: .string(text)
        }
        guard let value, accepts(value) else { throw .invalidArguments("\(key.rawValue) must be \(expectation)") }
        return value
    }

    /// A newline or a quote would let a value write its own lines into the generated Ghostty file.
    private static func isPlainName(_ text: String) -> Bool {
        !text.isEmpty && !text.unicodeScalars.contains { $0 == "\"" || $0.properties.generalCategory == .control }
    }

    private var expectation: String {
        switch self {
        case .toggle:
            "true or false"
        case let .number(range, step, unit):
            "a number from \(Self.format(range.lowerBound)) to \(Self.format(range.upperBound)) \(unit) in steps of \(Self.format(step))"
        case let .choice(choices):
            "one of " + choices.map(\.value).dropLast().joined(separator: ", ") + " or " + (choices.last?.value ?? "")
        case .text, .fontFamily:
            "a name without quotes or control characters"
        }
    }

    private static func format(_ number: Double) -> String {
        number.rounded() == number ? String(Int(number)) : String(number)
    }
}
