import KelpieCore

/// What a reply's chips show about the workers, taken from the model once for the whole conversation.
struct ReplyContext: Equatable, Sendable {
    struct Name: Equatable, Sendable {
        let text: String
        let terminal: TerminalID
    }

    struct Worker: Equatable, Sendable {
        let needsYou: Bool
        let jiraKey: String?
        let jiraStatus: String?
    }

    struct KnownPullRequest: Hashable, Sendable {
        let number: Int
        let path: String
        let status: String
    }

    /// What a chip's text depends on beyond the workers, so new data lays out only the replies that link to it.
    enum LinkKey: Hashable, Sendable {
        case pullRequest(String)
    }

    var names: [Name] = []
    var workers: [TerminalID: Worker] = [:]
    var pullRequests: [KnownPullRequest] = []

    /// The same links without the workers, for a conversation other than the orchestrator's.
    var withoutWorkers: ReplyContext {
        var context = self
        context.names = []
        context.workers = [:]
        return context
    }

    /// The links whose data differs from `old`, or nil when the workers changed, which can change any reply.
    func changedLinks(from old: ReplyContext) -> Set<LinkKey>? {
        guard names == old.names, workers == old.workers else { return nil }
        return Set(Set(pullRequests).symmetricDifference(old.pullRequests).map { LinkKey.pullRequest($0.path) })
    }
}

extension WorkspaceModel {
    var replyContext: ReplyContext {
        var context = ReplyContext()
        for row in workerRows {
            let space = Space.worktree(row.worker.worktree)
            let jira = jiraIssue(of: space)?.issue
            context.names += [jira?.key.rawValue, row.worker.branch, "terminal \(row.id.rawValue)"].compactMap { $0.map { .init(text: $0, terminal: row.id) } }
            context.workers[row.id] = .init(needsYou: row.group == .needsYou, jiraKey: jira?.key.rawValue, jiraStatus: jira?.status)
            if let pull = pullRequest(of: space) {
                context.pullRequests.append(.init(number: pull.number, path: pull.url.path.trimmingCharacters(in: ["/"]), status: pull.status.label))
            }
        }
        return context
    }
}
