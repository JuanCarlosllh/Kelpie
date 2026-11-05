import Foundation

/// Turns what the URL field or a command holds into a URL a browser tab may load: http, https or the blank page.
public enum BrowserAddress {
    public static let blank = "about:blank"

    public static func url(from text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.lowercased() == blank { return URL(string: blank) }
        if text.contains("://") { return URL(string: text).flatMap { allowed($0) ? $0 : nil } }
        guard !hasScheme(text) else { return nil }
        let host = String(text.prefix { $0 != "/" && $0 != "?" && $0 != "#" })
        return URL(string: (isLocal(host) ? "http://" : "https://") + text).flatMap { allowed($0) ? $0 : nil }
    }

    public static func allowed(_ url: URL) -> Bool {
        switch url.scheme?.lowercased() {
        case "http", "https": url.host?.isEmpty == false
        case "about": url.absoluteString.lowercased() == blank
        default: false
        }
    }

    /// `localhost:3000` parses with the scheme `localhost`, so only a colon that a port does not follow marks a scheme.
    private static func hasScheme(_ text: String) -> Bool {
        guard !text.hasPrefix("["), let colon = text.firstIndex(of: ":") else { return false }
        let rest = text[text.index(after: colon)...].prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        return rest.isEmpty || !rest.allSatisfy(\.isNumber)
    }

    private static func isLocal(_ host: String) -> Bool {
        let name = host.hasPrefix("[") ? host : String(host.prefix { $0 != ":" }).lowercased()
        return name.hasPrefix("[") || name == "localhost" || name.hasSuffix(".localhost")
            || name.split(separator: ".").count == 4 && name.split(separator: ".").allSatisfy { UInt8($0) != nil }
    }
}
