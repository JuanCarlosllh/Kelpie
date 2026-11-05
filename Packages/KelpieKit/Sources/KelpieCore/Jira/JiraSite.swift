import Foundation

public enum JiraSite {
    /// The lowercased host of a bare host or an http(s) URL, or nil when it is not a plain DNS name.
    public static func host(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = trimmed.lowercased()
        let authority: Substring = if let scheme = ["https://", "http://"].first(where: lowered.hasPrefix) {
            trimmed.dropFirst(scheme.count).prefix { !"/?#".contains($0) }
        } else {
            Substring(trimmed)
        }
        return isBareHost(String(authority)) ? authority.lowercased() : nil
    }

    public static func isBareHost(_ text: String) -> Bool {
        text.wholeMatch(of: /[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*/) != nil
    }
}
