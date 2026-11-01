import KelpieCore

struct PullRequestRequest {
    let project: Project
    let branches: Set<String>
}

@MainActor
final class PullRequestTasks {
    private static let pollInterval: Duration = .seconds(60)

    private let finder: any PullRequestFinding
    private var refreshes: [ProjectID: PullRequestRefresh] = [:]
    private(set) var activities = PullRequestActivityRefresh()
    private var asking: Set<ProjectID> = []
    private var poll: Task<Void, Never>?
    var onChange: (() -> Void)?

    init(finder: any PullRequestFinding) {
        self.finder = finder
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
        guard !asking.contains(id), refreshes[id, default: PullRequestRefresh()].isDue(branches: request.branches, now: .now) else { return }
        asking.insert(id)
        defer { asking.remove(id) }
        let finder = finder
        do throws(PullRequestError) {
            let found = try await finder.pullRequests(for: request.branches.sorted(), in: request.project.folder)
            let needing = refreshes[id, default: PullRequestRefresh()].apply(found, branches: request.branches, at: .now)
            onChange?()
            guard !needing.isEmpty else { return }
            let threads = try await finder.threads(of: needing)
            refreshes[id]?.apply(threads: threads, at: .now)
            onChange?()
        } catch {
            guard refreshes[id, default: PullRequestRefresh()].fail(error, branches: request.branches, at: .now) else { return }
            Log.git.error("pull requests of project \(id.rawValue, privacy: .public) not read: \(error.description, privacy: .public)")
        }
    }
}
