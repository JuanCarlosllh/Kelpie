public struct SectionMatches: Equatable, Sendable {
    public let section: SettingSection
    public let settings: [SettingDescriptor]
}

public enum SettingsSearch {
    /// Nil means the query is blank and the window shows the selected section instead of results.
    public static func matches(_ query: String, in catalog: [SettingDescriptor]) -> [SectionMatches]? {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return nil }
        let found = catalog.filter { setting in
            let candidates = searchWords(of: setting)
            return words.allSatisfy { word in candidates.contains { $0.hasPrefix(word) } }
        }
        return SettingSection.allCases.compactMap { section in
            let settings = found.filter { $0.section == section }
            return settings.isEmpty ? nil : SectionMatches(section: section, settings: settings)
        }
    }

    private static func searchWords(of setting: SettingDescriptor) -> [String] {
        let text = ([setting.title, setting.section.title] + setting.keywords).joined(separator: " ").lowercased()
        return text.split { !$0.isLetter && !$0.isNumber }.map(String.init) + [setting.key.rawValue]
    }
}
