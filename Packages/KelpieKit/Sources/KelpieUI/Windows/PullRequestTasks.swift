import KelpieCore

struct PullRequestRequest {
    let project: Project
    let branches: Set<String>
    /// The issue prefixes of the project's workers, whose other branches may hold more pull requests of their task.
    var headPrefixes: Set<String> = []
}

@MainActor
final class PullRequestTasks {
    private static let pollInterval: Duration = .seconds(60)
    /// Arrowing through spaces asks only for the one the user stops on.
    private static let activitySettle: Duration = .milliseconds(300)

    private let finder: any PullRequestFinding
    private var refreshes: [ProjectID: PullRequestRefresh] = [:]
    private(set) var activities = PullRequestActivityRefresh()
    private var askingActivity: Set<String> = []
    private var settling: Task<Void, Never>?
    private var settlingID: String?
    private var asking: Set<ProjectID> = []
    private var poll: Task<Void, Never>?
    let links: GitHubLinkTasks
    var onChange: (() -> Void)?

    init(finder: any PullRequestFinding) {
        self.finder = finder
        links = GitHubLinkTasks(finder: finder)
        links.onChange = { [weak self] in self?.onChange?() }
    }

    func pullRequests(of project: ProjectID) -> [String: PullRequest] {
        refreshes[project]?.pullRequests ?? [:]
    }

    /// Projects are asked in parallel, one request each at a time, and only when due.
    func refresh(_ requests: [PullRequestRequest]) async {
        await withTaskGroup(of: Void.self) { group in
            for request in requests {
                group.addTask { await self.refresh(request) }
            }
        }
    }

    func startPolling(_ tick: @escaping @MainActor () async -> Void) {
        poll?.cancel()
        poll = Task {
            while await (try? Task.sleep(for: Self.pollInterval)) != nil {
                await tick()
            }
        }
    }

    private func refresh(_ request: PullRequestRequest) async {
        let id = request.project.id
        let prefixes = request.headPrefixes
        guard !asking.contains(id), refreshes[id, default: PullRequestRefresh()].isDue(branches: request.branches, prefixes: prefixes, now: .now)
        else { return }
        asking.insert(id)
        defer { asking.remove(id) }
        let finder = finder
        do throws(PullRequestError) {
            let found = try await finder.pullRequests(for: request.branches.sorted(), headPrefixes: prefixes.sorted(), in: request.project.folder)
            let needing = refreshes[id, default: PullRequestRefresh()].apply(found, branches: request.branches, prefixes: prefixes, at: .now)
            activities.keep(only: Set(refreshes.values.flatMap { $0.pullRequests.values.map(\.id) }))
            onChange?()
            guard !needing.isEmpty else { return }
            let threads = try await finder.threads(of: needing)
            refreshes[id]?.apply(threads: threads, at: .now)
            onChange?()
        } catch {
            let isNew = refreshes[id, default: PullRequestRefresh()].fail(error, branches: request.branches, prefixes: prefixes, at: .now)
            onChange?()
            guard isNew else { return }
            Log.git.error("pull requests of project \(id.rawValue, privacy: .public) not read: \(error.description, privacy: .public)")
        }
    }
}

extension PullRequestTasks {
    func sidebar(of project: ProjectID) -> PullRequestRefresh? {
        refreshes[project]
    }

    /// `sync()` calls this on every change, so a settling request for the same pull request is left to fire.
    /// Nil cancels it, as when the section hides or the space has no pull request.
    func scheduleActivity(of id: String?) {
        guard id != settlingID else { return }
        settling?.cancel()
        settling = nil
        settlingID = nil
        guard let id, !askingActivity.contains(id), activities.isDue(id, now: .now) else { return }
        settlingID = id
        settling = Task { [weak self] in
            guard await (try? Task.sleep(for: Self.activitySettle)) != nil, let self else { return }
            settling = nil
            settlingID = nil
            requestActivity(of: id)
        }
    }

    /// Runs in a task of its own: a cancelled task stops waiting for gh and reads its answer as a failure.
    private func requestActivity(of id: String) {
        guard !askingActivity.contains(id), activities.isDue(id, now: .now) else { return }
        askingActivity.insert(id)
        let finder = finder
        Task {
            defer { askingActivity.remove(id) }
            do throws(PullRequestError) {
                let activity = try await finder.activity(of: id)
                activities.apply(activity, at: .now)
            } catch {
                if activities.fail(error, of: id, at: .now) {
                    Log.git.error("activity of a pull request not read: \(error.description, privacy: .public)")
                }
            }
            onChange?()
        }
    }
}
