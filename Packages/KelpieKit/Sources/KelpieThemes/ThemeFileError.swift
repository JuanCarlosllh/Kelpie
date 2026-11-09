public enum ThemeFileError: Error, Equatable, Sendable, CustomStringConvertible {
    case unreadable(String)
    case notATheme(String)
    case outsideExtension(String)
    case tooDeep(String)

    public var description: String {
        switch self {
        case let .unreadable(path): "\(path) could not be read"
        case let .notATheme(path): "\(path) is not a theme file"
        case let .outsideExtension(path): "\(path) is outside the extension"
        case let .tooDeep(path): "\(path) is included more than \(VSCodeTheme.maxIncludeDepth) levels deep"
        }
    }
}

/// Paths inside an extension, as its manifest and its theme files give them.
enum ExtensionPath {
    static func resolve(_ relative: String, from file: String) throws(ThemeFileError) -> String {
        guard !relative.hasPrefix("/") else { throw .outsideExtension(relative) }
        var parts = file.split(separator: "/").dropLast().map(String.init)
        for part in relative.split(separator: "/") where part != "." {
            if part == ".." {
                guard parts.popLast() != nil else { throw .outsideExtension(relative) }
            } else {
                parts.append(String(part))
            }
        }
        guard !parts.isEmpty else { throw .outsideExtension(relative) }
        return parts.joined(separator: "/")
    }
}
