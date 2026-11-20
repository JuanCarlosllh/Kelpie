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

    struct KnownPullRequest: Equatable, Sendable {
        let number: Int
        let path: String
        let status: String
    }

    var names: [Name] = []
    var workers: [TerminalID: Worker] = [:]
    var pullRequests: [KnownPullRequest] = []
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
