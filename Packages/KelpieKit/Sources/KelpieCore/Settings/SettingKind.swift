import Foundation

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
    case theme(ThemeSlot)
    case text
    case fontFamily
    case host
    case secret

    public func accepts(_ value: SettingValue) -> Bool {
        switch (self, value) {
        case (.toggle, .bool): true
        case let (.number(range, step, _), .number(number)): range.contains(number) && number.truncatingRemainder(dividingBy: step) == 0
        case let (.choice(choices), .string(text)): choices.contains { $0.value == text }
        case let (.text, .string(text)), let (.fontFamily, .string(text)): Self.isPlainName(text)
        case let (.host, .string(text)): JiraSite.isBareHost(text)
        case let (.theme, .string(text)): ThemeCatalog.isThemeID(text)
        default: false
        }
    }

    /// A theme must be in the catalog to be set, while a stored one only needs the shape of an id, so a removed import reads as unset.
    func parse(_ text: String, key: SettingKey, themes: ThemeCatalog = .bundled) throws(CommandError) -> SettingValue {
        let value: SettingValue? = switch self {
        case .toggle: Bool(text).map(SettingValue.bool)
        case .number: Double(text).map(SettingValue.number)
        case .choice, .fontFamily: .string(text)
        case let .theme(slot): themes.contains(text, for: slot) ? .string(text) : nil
        case .text: .string(text.trimmingCharacters(in: .whitespacesAndNewlines))
        case .host: JiraSite.host(from: text).map(SettingValue.string)
        case .secret: throw .invalidArguments("set the token in the settings window")
        }
        guard let value, accepts(value) else { throw .invalidArguments("\(key.rawValue) must be \(expectation(themes: themes))") }
        return value
    }

    /// A newline or a quote would let a value write its own lines into the generated Ghostty file.
    private static func isPlainName(_ text: String) -> Bool {
        !text.isEmpty && !text.unicodeScalars.contains { $0 == "\"" || $0.properties.generalCategory == .control }
    }

    private func expectation(themes: ThemeCatalog) -> String {
        switch self {
        case .toggle:
            "true or false"
        case let .number(range, step, unit):
            "a number from \(SettingValue.number(range.lowerBound).text) to \(SettingValue.number(range.upperBound).text) \(unit)"
                + " in steps of \(SettingValue.number(step).text)"
        case let .choice(choices):
            Self.oneOf(choices)
        case let .theme(slot):
            Self.oneOf(themes.choices(for: slot))
        case .text, .fontFamily:
            "a name without quotes or control characters"
        case .host:
            "a host name such as acme.atlassian.net"
        case .secret:
            "set in the settings window"
        }
    }

    private static func oneOf(_ choices: [SettingChoice]) -> String {
        "one of " + choices.map(\.value).dropLast().joined(separator: ", ") + " or " + (choices.last?.value ?? "")
    }
}
