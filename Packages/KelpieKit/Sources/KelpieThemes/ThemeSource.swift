import Foundation
import KelpieCore

/// A GitHub repository URL as the user gives it, with the branch and folder of a tree URL.
struct ThemeSource: Equatable, Sendable {
    static let usage = "give the URL of a GitHub repository, such as https://github.com/owner/repo"

    let owner: String
    let repository: String
    let ref: String
    let folder: String

    static func parse(_ text: String) throws(CommandError) -> ThemeSource {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme?.lowercased() == "https",
              ["github.com", "www.github.com"].contains(url.host()?.lowercased() ?? "")
        else { throw .invalidArguments(usage) }
        let parts = url.path(percentEncoded: false).split(separator: "/").map(String.init)
        guard parts.count >= 2, parts.count == 2 || (parts[2] == "tree" && parts.count >= 4) else { throw .invalidArguments(usage) }
        let repository = parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : parts[1]
        let ref = parts.count > 3 ? parts[3] : "HEAD"
        let folder = Array(parts.dropFirst(4))
        guard ([parts[0], repository, ref] + folder).allSatisfy(isName) else { throw .invalidArguments(usage) }
        return ThemeSource(owner: parts[0], repository: repository, ref: ref, folder: folder.joined(separator: "/"))
    }

    var url: String {
        "https://github.com/\(owner)/\(repository)" + (ref == "HEAD" && folder.isEmpty ? "" : "/tree/\(ref)" + (folder.isEmpty ? "" : "/\(folder)"))
    }

    var place: String {
        folder.isEmpty ? "the root of \(owner)/\(repository)" : "\(folder) of \(owner)/\(repository)"
    }

    func raw(_ path: String) -> URL {
        ThemeTransport.raw.appending(path: [owner, repository, ref, folder, path].filter { !$0.isEmpty }.joined(separator: "/"))
    }

    static func isName(_ text: String) -> Bool {
        !text.isEmpty && text != "." && text != ".."
            && text.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "-._".unicodeScalars.contains($0)) }
    }
}

/// The `package.json` of a VS Code extension, as far as its colour themes go.
struct ThemeManifest: Equatable, Sendable {
    let publisher: String
    let name: String
    let title: String
    let themes: [ThemeDownload.Theme]

    var extensionID: String {
        "\(publisher).\(name)".lowercased()
    }

    /// Labels such as `%themeLabel%` come from `package.nls.json`.
    var isLocalised: Bool {
        ([title] + themes.map(\.label)).contains { Self.key(of: $0) != nil }
    }

    static func parse(_ data: Data, in place: String, publisher: String, name: String) throws(CommandError) -> ThemeManifest {
        guard let object = try? JSONSerialization.jsonObject(with: data, options: .json5Allowed) as? [String: Any] else {
            throw .invalidArguments("the package.json at \(place) is not JSON")
        }
        let listed = (object["contributes"] as? [String: Any])?["themes"] as? [Any] ?? []
        let themes = listed.compactMap { item -> ThemeDownload.Theme? in
            guard let theme = item as? [String: Any], let path = theme["path"] as? String else { return nil }
            return ThemeDownload.Theme(label: theme["label"] as? String ?? theme["id"] as? String ?? path, uiTheme: theme["uiTheme"] as? String, path: path)
        }
        guard !themes.isEmpty else { throw .invalidArguments("the extension at \(place) lists no colour themes") }
        let named = object["name"] as? String ?? name
        return ThemeManifest(
            publisher: object["publisher"] as? String ?? publisher, name: named, title: object["displayName"] as? String ?? named, themes: themes,
        )
    }

    func labelled(by data: Data?) -> ThemeManifest {
        let strings = data.flatMap { try? JSONSerialization.jsonObject(with: $0, options: .json5Allowed) as? [String: Any] } ?? [:]
        func label(_ text: String) -> String {
            guard let key = Self.key(of: text) else { return text }
            return strings[key] as? String ?? (strings[key] as? [String: Any])?["message"] as? String ?? key
        }
        return ThemeManifest(
            publisher: publisher, name: name, title: label(title),
            themes: themes.map { ThemeDownload.Theme(label: label($0.label), uiTheme: $0.uiTheme, path: $0.path) },
        )
    }

    private static func key(of text: String) -> String? {
        text.count > 2 && text.hasPrefix("%") && text.hasSuffix("%") ? String(text.dropFirst().dropLast()) : nil
    }
}
