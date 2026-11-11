import Foundation

/// A project as the orchestrator sees it, so it can match an issue to the repository that holds its code.
public struct ProjectListing: Codable, Sendable, Equatable {
    public let name: String
    public let folder: String
    /// The URL of the `origin` remote, missing outside git or without one.
    public let remote: String?

    public init(name: String, folder: String, remote: String?) {
        self.name = name
        self.folder = folder
        self.remote = remote
    }
}

/// The orchestrator asks, and only the user clones, as with an approval.
public struct CloneRequest: Codable, Sendable, Equatable {
    public let url: String
    public let reason: String
    public let raised: Date

    public init(url: String, reason: String, raised: Date) {
        self.url = url
        self.reason = reason
        self.raised = raised
    }

    public init(arguments: [String: String], at date: Date = Date()) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "url", "reason")
        let url = try Self.url(in: arguments)
        let reason = arguments["reason"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !reason.isEmpty else { throw .invalidArguments("reason is required, such as the issue that needs the repository") }
        self.init(url: url, reason: reason, raised: date)
    }

    public static func url(in arguments: [String: String]) throws(CommandError) -> String {
        let url = arguments["url"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard folderName(of: url) != nil else { throw .invalidArguments(CloneError.invalidURL.description) }
        return url
    }

    /// Only https, ssh, scp-like and file URLs, so a transport that runs a command or an option to git never gets through.
    public static func folderName(of url: String) -> String? {
        guard !url.hasPrefix("-"), !url.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        let scp = url.wholeMatch(of: /[A-Za-z0-9._-]+@[A-Za-z0-9.-]+:[^\/].*/) != nil
        guard scp || ["https://", "ssh://", "file://"].contains(where: url.hasPrefix) else { return nil }
        var name = url.split(whereSeparator: { $0 == "/" || $0 == ":" }).last.map(String.init) ?? ""
        if name.hasSuffix(".git") { name.removeLast(4) }
        guard name != ".", name != "..", name.wholeMatch(of: /[A-Za-z0-9._-]+/) != nil else { return nil }
        return name
    }

    public static func sameRepository(_ first: String, _ second: String) -> Bool {
        normalized(first) == normalized(second)
    }

    private static func normalized(_ url: String) -> String {
        var text = url.lowercased()
        while text.hasSuffix("/") {
            text.removeLast()
        }
        if text.hasSuffix(".git") { text.removeLast(4) }
        return text
    }
}

public enum CloneError: Error, Equatable, CustomStringConvertible {
    case invalidURL
    case noProjectsFolder
    case folderExists(String)
    case gitFailed

    public var description: String {
        switch self {
        case .invalidURL: "url must be an https, ssh or file URL of a git repository, such as git@github.com:acme/app.git"
        case .noProjectsFolder: "set the projects folder in Settings > Orchestrator first"
        case let .folderExists(path): "\(path) already exists and is not a clone of this repository"
        case .gitFailed: "git clone failed, see scripts/logs.sh"
        }
    }
}

public protocol RepositoryCloning: Sendable {
    func clone(_ url: String, to path: String) async throws(CloneError)
    func remote(of folder: String) async -> String?
}

public extension SettingDescriptor {
    static let projectsFolder = SettingDescriptor(
        key: "orchestrator.projects-folder", title: "Projects folder", keywords: ["clone", "repositories", "repository", "path"], section: .orchestrator,
        group: "Projects", kind: .text,
        note: "Where a repository goes when you let the orchestrator clone it. Kelpie adds the clone as a project.", defaultTitle: "~/Projects",
    )
}

public enum ProjectsFolder {
    /// The setting's folder with `~` expanded, or nil while it is unset.
    public static func path(values: SettingValues, home: String) -> String? {
        guard case let .string(text) = values.effective(SettingDescriptor.projectsFolder.key), !text.isEmpty else { return nil }
        if text == "~" { return home }
        if text.hasPrefix("~/") { return home + text.dropFirst() }
        return text.hasPrefix("/") ? text : nil
    }
}
