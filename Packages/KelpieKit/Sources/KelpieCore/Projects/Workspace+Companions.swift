import Foundation

/// A folder where an agent of another space edited files. The link outlives the agent, so it names both ends by folder.
public struct CompanionLink: Codable, Equatable, Sendable {
    /// The folder of the space the agent runs in.
    public let home: String
    public let folder: String
    public var edited: Date

    public init(home: String, folder: String, edited: Date) {
        self.home = home
        self.folder = folder
        self.edited = edited
    }
}

public enum CompanionTarget: Equatable, Sendable {
    case space(Space)
    /// No project holds the file, so only git can tell which checkout it belongs to.
    case outside
}

public extension Workspace {
    /// The sidebar counts minutes, and each saved change rewrites the projects file.
    static let companionEditStep: TimeInterval = 60

    var companionLinks: [CompanionLink] {
        saved.companions ?? []
    }

    /// The folder a project space shows. The Scratchpad and the orchestrator have none a companion could name.
    func folder(of space: Space) -> String? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .project(id): project(id)?.folder
        case let .worktree(path): contains(space) ? path : nil
        }
    }

    /// The project space whose folder is exactly `folder`, so a link that names a gone space reads as outside.
    func space(atFolder folder: String) -> Space? {
        if let project = saved.projects.first(where: { $0.folder == folder }) { return .project(project.id) }
        return contains(.worktree(folder)) ? .worktree(folder) : nil
    }

    /// The innermost space whose folder holds `path`. A worktree inside the repository folder wins over the base around it,
    /// and a project folder wins over a worktree at the same place.
    func space(holding path: String) -> Space? {
        var best: (space: Space, length: Int)?
        func consider(_ folder: String, as space: Space) {
            guard path == folder || path.hasPrefix(folder + "/"), folder.count >= best?.length ?? 0 else { return }
            if case .worktree = space, folder.count == best?.length { return }
            best = (space, folder.count)
        }
        for worktree in ownedWorktrees().values.joined() {
            consider(worktree.path, as: .worktree(worktree.path))
        }
        for project in saved.projects {
            if let base = base(of: project.id)?.path { consider(base, as: .project(project.id)) }
            consider(project.folder, as: .project(project.id))
        }
        return best?.space
    }

    /// What an edit at `path` by an agent of `home` links, or nil when it stays home or `home` can have no companions.
    func companionTarget(ofEditAt path: String, from home: Space) -> CompanionTarget? {
        guard folder(of: home) != nil else { return nil }
        guard let space = space(holding: path) else { return .outside }
        return space == home ? nil : .space(space)
    }

    func companions(of home: Space) -> [CompanionLink] {
        guard let folder = folder(of: home) else { return [] }
        return companionLinks.filter { $0.home == folder }
    }

    /// The spaces whose agents edit in `space`, in the order their links were made.
    func homes(of space: Space) -> [Space] {
        guard let folder = folder(of: space) else { return [] }
        return companionLinks.filter { $0.folder == folder }.compactMap { self.space(atFolder: $0.home) }
    }

    /// Links `folder` to `home`, or moves the time of its last edit. Answers whether the link is new.
    @discardableResult
    mutating func link(_ folder: String, to home: Space, at date: Date) -> Bool {
        guard let homeFolder = self.folder(of: home), folder != homeFolder else { return false }
        var links = companionLinks
        guard let index = links.firstIndex(where: { $0.home == homeFolder && $0.folder == folder }) else {
            links.append(CompanionLink(home: homeFolder, folder: folder, edited: date))
            saved.companions = links
            return true
        }
        if date.timeIntervalSince(links[index].edited) >= Self.companionEditStep {
            links[index].edited = date
            saved.companions = links
        }
        return false
    }

    /// Without a home, every space lets go of `folder`.
    mutating func unlink(_ folder: String, from home: Space?) throws(CommandError) {
        let homeFolder = try home.map { home throws(CommandError) in
            guard let folder = self.folder(of: home) else { throw .invalidArguments("space \(home.argument) has no companions") }
            return folder
        }
        let kept = companionLinks.filter { link in link.folder != folder || homeFolder.map { $0 != link.home } == true }
        guard kept.count < companionLinks.count else { throw .invalidArguments("no companion with this folder") }
        saved.companions = kept.isEmpty ? nil : kept
    }

    /// The companions that may go with `homes`: quiet worktrees that no other space works from. A base, a checkout outside
    /// every project, a worktree with tabs of its own and one in `sparing` stay, and only lose their link.
    func removableCompanions(of homes: [Space], sparing: Set<String> = []) -> [String] {
        let homeFolders = Set(homes.compactMap(folder(of:)))
        let linked = companionLinks.filter { homeFolders.contains($0.home) }.map(\.folder)
        return linked.reduce(into: [String]()) { found, folder in
            guard !found.contains(folder), !homeFolders.contains(folder), !sparing.contains(folder),
                  case let .worktree(path)? = space(atFolder: folder), terminals(in: .worktree(path)).isEmpty, !isDeleting(.worktree(path)),
                  companionLinks.allSatisfy({ $0.folder != folder || homeFolders.contains($0.home) })
            else { return }
            found.append(path)
        }
    }

    /// A deleted worktree or a removed project takes its links with it, at either end.
    mutating func forgetCompanions(at folders: Set<String>) {
        let kept = companionLinks.filter { !folders.contains($0.home) && !folders.contains($0.folder) }
        guard kept.count < companionLinks.count else { return }
        saved.companions = kept.isEmpty ? nil : kept
    }

    /// A folder that went away outside Kelpie, such as a worktree that an agent removed with git, ends its links.
    mutating func pruneCompanions(exists: (String) -> Bool) {
        forgetCompanions(at: Set(companionLinks.flatMap { [$0.home, $0.folder] }.filter { !exists($0) }))
    }
}

public struct CompanionUnlinkRequest: Equatable, Sendable {
    public let folder: String
    /// Nil lets every home go of the folder, as Unlink on the companion's own row does.
    public let home: Space?

    public init(folder: String, home: Space?) {
        self.folder = folder
        self.home = home
    }

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "folder", "space")
        guard let folder = arguments["folder"], folder.hasPrefix("/") else { throw .invalidArguments("folder must be an absolute path") }
        let home = try arguments["space"].map { value throws(CommandError) in try Space.target(in: ["space": value]) }
        self.init(folder: Folder.realPath(folder) ?? folder, home: home)
    }
}

/// One link of `state`: the home space by its `space` argument, the companion's folder, and the companion space's
/// argument, missing for a checkout outside every project.
public struct CompanionSnapshot: Codable, Sendable, Equatable {
    public let space: String
    public let folder: String
    public let companion: String?
    public let edited: String

    public init(space: String, folder: String, companion: String?, edited: String) {
        self.space = space
        self.folder = folder
        self.companion = companion
        self.edited = edited
    }
}

public extension Workspace {
    func companionSnapshots() -> [CompanionSnapshot] {
        companionLinks.compactMap { link in
            space(atFolder: link.home).map { home in
                CompanionSnapshot(
                    space: home.argument, folder: link.folder, companion: space(atFolder: link.folder)?.argument, edited: link.edited.formatted(.iso8601),
                )
            }
        }
    }
}
