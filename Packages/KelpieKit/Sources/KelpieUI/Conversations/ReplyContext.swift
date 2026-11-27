import AppKit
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

    /// An issue on the Jira site, as a chip shows it. The type's icon is an image that never changes once loaded.
    struct JiraChip: Equatable, @unchecked Sendable {
        let summary: String
        let status: String
        let category: IssueStatusCategory
        let icon: NSImage?
    }

    /// What a chip's text depends on beyond the workers, so new data lays out only the replies that link to it.
    enum LinkKey: Hashable, Sendable {
        case pullRequest(String)
        case jira(JiraIssueKey)
        case gitHub(GitHubNumber)
        /// A key of a project Jira has not confirmed yet, which a confirmed project turns into a chip.
        case jiraProject(String)
    }

    /// Who the agent is, as the header of each of its turns names it.
    var speaker = "Claude Code"
    var names: [Name] = []
    var workers: [TerminalID: Worker] = [:]
    var pullRequests: [KnownPullRequest] = []
    /// Only links on this site get the issues' data, since only its issues are asked for.
    var jiraSite: String?
    var jiraIssues: [JiraIssueKey: JiraChip] = [:]
    /// Only links on github.com get these, since only they are asked for.
    var gitHubItems: [GitHubNumber: GitHubItem] = [:]

    /// The projects Jira knows an issue of, whose keys without a link are worth asking about.
    var jiraProjects: Set<String> {
        Set(jiraIssues.keys.map(\.project))
    }

    /// The same links without the workers, for a conversation other than the orchestrator's.
    var withoutWorkers: ReplyContext {
        var context = self
        context.names = []
        context.workers = [:]
        return context
    }

    /// The links whose data differs from `old`, or nil when the workers changed, which can change any reply.
    func changedLinks(from old: ReplyContext) -> Set<LinkKey>? {
        guard names == old.names, workers == old.workers, jiraSite == old.jiraSite, speaker == old.speaker else { return nil }
        var changed = Set(Set(pullRequests).symmetricDifference(old.pullRequests).map { LinkKey.pullRequest($0.path) })
        for key in Set(jiraIssues.keys).union(old.jiraIssues.keys) where jiraIssues[key] != old.jiraIssues[key] {
            changed.insert(.jira(key))
        }
        for project in jiraProjects.symmetricDifference(old.jiraProjects) {
            changed.insert(.jiraProject(project))
        }
        for number in Set(gitHubItems.keys).union(old.gitHubItems.keys) where gitHubItems[number] != old.gitHubItems[number] {
            changed.insert(.gitHub(number))
        }
        return changed
    }
}

/// The issues of the Jira site that conversations' chips may name, by key.
struct ConversationJira: Equatable {
    var site: String?
    var issues: [JiraIssueKey: ReplyContext.JiraChip] = [:]
}

/// The links of a conversation list's rows near the screen whose data the window can ask for.
struct ConversationLinks: Equatable {
    var jira: Set<JiraIssueKey> = []
    var gitHub: Set<GitHubNumber> = []
}

extension WorkspaceModel {
    /// The list's links replace those it reported before. No links take the list's away.
    func mentionLinks(_ links: ConversationLinks, from list: ObjectIdentifier) {
        window?.mentionLinks(links, from: list)
    }

    func jiraDetails(of key: JiraIssueKey) async -> IssueDetails? {
        await window?.jiraTasks.cachedDetails(of: key)
    }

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
        context.jiraSite = conversationJira.site
        context.jiraIssues = conversationJira.issues
        context.gitHubItems = conversationGitHub
        return context
    }
}
