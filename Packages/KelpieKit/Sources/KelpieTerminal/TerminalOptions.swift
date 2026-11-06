import KelpieCore

struct GhosttyOption: Sendable {
    enum Reading: Sendable { case bool, float, text, unreadable }

    enum Conversion: Sendable {
        case plain
        /// A later file appends to a list option, so the list is emptied before Kelpie's value.
        case replacesList
        case megabytesToBytes
        case clipboardToggle
    }

    let name: String
    let reading: Reading
    let conversion: Conversion
    /// What Ghostty does when an optional option is unset, which `ghostty_config_get` reports as no value.
    let unset: SettingValue?

    init(_ name: String, _ reading: Reading, conversion: Conversion = .plain, unset: SettingValue? = nil) {
        self.name = name
        self.reading = reading
        self.conversion = conversion
        self.unset = unset
    }

    func lines(for value: SettingValue) -> [String] {
        switch (conversion, value) {
        case (.replacesList, _): ["\(name) = \"\"", "\(name) = \(value.text)"]
        case let (.megabytesToBytes, .number(megabytes)): ["\(name) = \(Int(megabytes * 1_000_000))"]
        case let (.clipboardToggle, .bool(isOn)): ["\(name) = \(isOn ? "clipboard" : "none")"]
        default: ["\(name) = \(value.text)"]
        }
    }

    func setting(from ghostty: SettingValue) -> SettingValue {
        guard conversion == .clipboardToggle, case let .string(text) = ghostty else { return ghostty }
        return .bool(text != "none")
    }
}

enum TerminalOptions {
    static let options: [SettingKey: GhosttyOption] = [
        SettingDescriptor.fontFamily.key: GhosttyOption("font-family", .unreadable, conversion: .replacesList),
        SettingDescriptor.fontSize.key: GhosttyOption("font-size", .float),
        SettingDescriptor.fontThicken.key: GhosttyOption("font-thicken", .bool),
        SettingDescriptor.cursorStyle.key: GhosttyOption("cursor-style", .text),
        SettingDescriptor.cursorBlink.key: GhosttyOption("cursor-style-blink", .bool, unset: .bool(true)),
        SettingDescriptor.paddingX.key: GhosttyOption("window-padding-x", .unreadable),
        SettingDescriptor.paddingY.key: GhosttyOption("window-padding-y", .unreadable),
        SettingDescriptor.optionAsAlt.key: GhosttyOption("macos-option-as-alt", .text, unset: .string("false")),
        SettingDescriptor.copyOnSelect.key: GhosttyOption("copy-on-select", .text, conversion: .clipboardToggle),
        SettingDescriptor.hideMouseWhileTyping.key: GhosttyOption("mouse-hide-while-typing", .bool),
        SettingDescriptor.scrollbackSize.key: GhosttyOption("scrollback-limit-bytes", .unreadable, conversion: .megabytesToBytes),
    ]

    static func file(for values: SettingValues, imported: [String: String] = [:]) -> String {
        (BuiltInSettings.all.flatMap { setting -> [String] in
            guard let value = values.effective(setting.key), let option = options[setting.key] else { return [] }
            return option.lines(for: value)
        } + GhosttyThemes.lines(for: values, imported: imported)).map { $0 + "\n" }.joined()
    }

    static func value(of key: SettingKey, in config: GhosttyConfig) -> SettingValue? {
        guard let option = options[key] else { return nil }
        let ghostty: SettingValue? = switch option.reading {
        case .bool: config.bool(option.name).map(SettingValue.bool)
        case .float: config.float(option.name).map { .number(Double($0)) }
        case .text: config.text(option.name).map(SettingValue.string)
        case .unreadable: nil
        }
        guard let ghostty else { return option.unset }
        return option.setting(from: ghostty)
    }

    /// `user` holds the user's files and the bundled file, `defaults` only the bundled file.
    static func inherited(user: GhosttyConfig, defaults: GhosttyConfig) -> [SettingKey: InheritedSetting] {
        options.keys.reduce(into: [:]) { inherited, key in
            let value = value(of: key, in: user)
            inherited[key] = InheritedSetting(value: value, isFromGhosttyConfig: value != nil && value != Self.value(of: key, in: defaults))
        }
    }
}
