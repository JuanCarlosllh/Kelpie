import KelpieCore

@MainActor
final class WorktreeTasks {
    private let worktrees: any WorktreeManaging
    private(set) var busy: Set<ProjectID> = []
    var onChange: (() -> Void)?
    private var refreshes = 0
    private var applied: [ProjectID: Int] = [:]
    private var waiting: [ProjectID: [CheckedContinuation<Void, Never>]] = [:]

    init(worktrees: any WorktreeManaging) {
        self.worktrees = worktrees
    }

    /// Git takes lock files in the repository, so one project creates or deletes one worktree at a time.
    func whileBusy<T>(_ project: ProjectID, _ work: () async throws -> T) async throws -> T {
        guard busy.insert(project).inserted else { throw WorktreeError.busy }
        onChange?()
        defer {
            busy.remove(project)
            waiting.removeValue(forKey: project)?.forEach { $0.resume() }
            onChange?()
        }
        return try await work()
    }

    /// Several deletions of one project are asked for at once, so each waits its turn instead of failing.
    func whenFree<T>(_ project: ProjectID, _ work: () async throws -> T) async throws -> T {
        while busy.contains(project) {
            await withCheckedContinuation { waiting[project, default: []].append($0) }
        }
        return try await whileBusy(project, work)
    }

    /// The fetch of the base runs inside the busy lock, so it never races other git work on the project.
    func add(at path: String, start: WorktreeStart, checkout: WorktreeCheckout, in project: Project) async throws -> WorktreeAddition {
        try await whileBusy(project.id) { try await worktrees.add(at: path, start: start, checkout: checkout, in: project.folder) }
    }

    func folders(of base: String, under parent: String, in project: Project) async throws(WorktreeError) -> [String] {
        try await worktrees.folders(of: base, under: parent, in: project.folder)
    }

    func defaultBase(of project: Project) async throws(WorktreeError) -> String {
        try await worktrees.defaultBase(in: project.folder)
    }

    func branches(of project: Project) async throws(WorktreeError) -> [ListedBranch] {
        try await worktrees.branches(in: project.folder)
    }

    func deletion(of path: String, in project: Project) async throws(WorktreeError) -> WorktreeDeletion {
        try await worktrees.deletion(of: path, in: project.folder)
    }

    func delete(at path: String, in project: Project, branches: [String], unlocking: Bool) async throws(WorktreeError) {
        try await worktrees.delete(at: path, in: project.folder, branches: branches, unlocking: unlocking)
    }

    func checkout(holding file: String) async -> String? {
        await worktrees.checkout(holding: file)
    }

    func fetchMain(of project: Project) async -> Bool {
        await worktrees.fetchMain(in: project.folder)
    }

    /// Projects are listed in parallel, and an older refresh that finishes late never replaces a newer list.
    func refresh(_ projects: [Project], apply: (ProjectID, [Worktree]?) -> Void) async {
        refreshes += 1
        let refresh = refreshes
        let worktrees = worktrees
        await withTaskGroup(of: (ProjectID, WorktreeListing).self) { group in
            for project in projects {
                group.addTask { await (project.id, WorktreeListing(worktrees, folder: project.folder)) }
            }
            for await (id, listing) in group where refresh > applied[id, default: 0] {
                switch listing {
                case let .listed(list):
                    applied[id] = refresh
                    apply(id, list)
                case let .failed(error):
                    Log.git.error("worktrees of project \(id.rawValue, privacy: .public) not listed: \(error.description, privacy: .public)")
                }
            }
        }
    }
}

private enum WorktreeListing: Sendable {
    case listed([Worktree]?)
    case failed(WorktreeError)

    init(_ worktrees: any WorktreeManaging, folder: String) async {
        do throws(WorktreeError) {
            self = try await .listed(worktrees.list(in: folder))
        } catch .notRepository {
            self = .listed(nil)
        } catch {
            self = .failed(error)
        }
    }
}
