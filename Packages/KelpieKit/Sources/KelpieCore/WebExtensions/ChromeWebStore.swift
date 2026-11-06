import Foundation

public enum UpdateCheck: Equatable, Sendable {
    case available(version: String, package: URL, size: Int, sha256: String)
    case current
    case unavailable(status: String)
}

public struct UpdateReplyError: Error, Equatable, CustomStringConvertible {
    public var description: String {
        "the Chrome Web Store sent an update reply Kelpie cannot trust: not https, malformed or incomplete"
    }
}

/// The Chrome Web Store: the id on an extension's page, and the update service that names the package to download.
public enum ChromeWebStore {
    public static let updateService = URL(string: "https://clients2.google.com/service/update2/crx")!
    /// The service hides extensions that need a newer Chrome than this one.
    static let chromeVersion = "140.0"
    public static let noVersion = "0.0.0.0"

    public static func extensionID(from url: URL) -> String? {
        guard url.scheme == "https" else { return nil }
        let components = url.pathComponents.dropFirst()
        let detail: ArraySlice<String>
        switch url.host() {
        case "chromewebstore.google.com":
            detail = components
        case "chrome.google.com" where components.first == "webstore":
            detail = components.dropFirst()
        default:
            return nil
        }
        let rest = Array(detail.dropFirst())
        guard detail.first == "detail" else { return nil }
        // detail/[slug/]<id>[/reviews], so the id is first or second with at most one tab after it.
        return [1, 0].filter { $0 < rest.count && rest.count - $0 <= 2 }.map { rest[$0] }.first(where: ExtensionID.isValid)
    }

    /// One request asks for every extension; an install asks with `noVersion`.
    public static func updateCheckURL(for extensions: [(id: String, version: String)], service: URL = updateService) -> URL {
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "."))
        let escaped = { (text: String) in text.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }
        let asked = extensions.map { id, version in "x=" + escaped("id=\(escaped(id))&v=\(escaped(version))&uc") }
        var components = URLComponents(url: service, resolvingAgainstBaseURL: false)
        components?.percentEncodedQuery = (["response=updatecheck", "prodversion=\(chromeVersion)", "acceptformat=crx3"] + asked)
            .joined(separator: "&")
        return components?.url ?? service
    }

    public static func updateChecks(in reply: Data) throws(UpdateReplyError) -> [String: UpdateCheck] {
        let reader = UpdateReplyReader()
        let parser = XMLParser(data: reply)
        parser.delegate = reader
        guard parser.parse(), reader.isWellFormed else { throw UpdateReplyError() }
        return reader.checks
    }
}

private final class UpdateReplyReader: NSObject, XMLParserDelegate {
    var checks: [String: UpdateCheck] = [:]
    private var sawRoot = false
    private var failed = false
    private var app: String?

    var isWellFormed: Bool {
        sawRoot && !failed
    }

    func parser(_: XMLParser, didStartElement name: String, namespaceURI _: String?, qualifiedName _: String?, attributes: [String: String] = [:]) {
        switch name {
        case "gupdate":
            sawRoot = true
        case "app":
            app = attributes["appid"]
            guard let app else { return failed = true }
            if let status = attributes["status"], status != "ok", checks[app] == nil { checks[app] = .unavailable(status: status) }
        case "updatecheck":
            guard let app else { return failed = true }
            guard checks[app] == nil else { return }
            checks[app] = check(from: attributes)
            if checks[app] == nil { failed = true }
        default:
            break
        }
    }

    func parser(_: XMLParser, didEndElement name: String, namespaceURI _: String?, qualifiedName _: String?) {
        if name == "app" { app = nil }
    }

    private func check(from attributes: [String: String]) -> UpdateCheck? {
        switch attributes["status"] {
        case "noupdate":
            return .current
        case "ok":
            guard let version = attributes["version"], !version.isEmpty,
                  let package = attributes["codebase"].flatMap(URL.init(string:)), package.scheme == "https", package.host() != nil,
                  let size = attributes["size"].flatMap(Int.init), size > 0, let sha256 = attributes["hash_sha256"],
                  sha256.count == 64, sha256.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
            return .available(version: version, package: package, size: size, sha256: sha256.lowercased())
        case let status?:
            return .unavailable(status: status)
        case nil:
            return nil
        }
    }
}
