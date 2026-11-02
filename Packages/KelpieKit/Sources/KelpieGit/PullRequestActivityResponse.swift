import Foundation
import KelpieCore

enum PullRequestActivityResponse {
    /// A null node means GitHub no longer shows the pull request to this account.
    static func decode(_ output: String) throws(PullRequestError) -> ActivityReply {
        let envelope: Envelope<ActivityData> = try PullRequestResponse.parse(output)
        guard let node = envelope.data?.node else { throw .failed }
        return node.reply
    }
}

/// The activity, and where the history of its commit statuses lives.
struct ActivityReply: Sendable {
    let activity: PullRequestActivity
    let repository: String?
    let commit: String?
    /// The end of each finished commit status, by check ID. GraphQL keeps no start for them.
    let statusEnds: [String: Date]

    func isTimed(by runs: [String: StatusRun]) -> Bool {
        activity.checks.allSatisfy { check in statusEnds[check.id].map { runs[check.name]?.end == $0 } ?? true }
    }

    /// A run that ended at another time belongs to another post of the status, so it gives no start.
    func activity(timedBy runs: [String: StatusRun], emoji: [String: String] = [:]) -> PullRequestActivity {
        let checks = activity.checks.map { check in
            guard let end = statusEnds[check.id], let run = runs[check.name], run.end == end, let start = run.start else { return check }
            return check.started(at: start)
        }
        return PullRequestActivity(
            id: activity.id,
            checks: checks,
            moreChecks: activity.moreChecks,
            reviews: activity.reviews,
            requested: activity.requested,
            threads: activity.threads,
            hasMoreThreads: activity.hasMoreThreads,
            comments: activity.comments,
            hasMoreComments: activity.hasMoreComments,
            emoji: emoji,
        )
    }
}

private extension PullRequestCheck {
    func started(at start: Date) -> PullRequestCheck {
        PullRequestCheck(
            id: id,
            name: name,
            outcome: outcome,
            isRequired: isRequired,
            detailsURL: detailsURL,
            pageURL: pageURL,
            source: source,
            summary: summary,
            startedAt: start,
            completedAt: completedAt,
        )
    }
}

private struct ActivityData: Decodable {
    let node: ActivityNode?
}

private struct Repository: Decodable {
    let nameWithOwner: String
}

private struct Counted<Node: Decodable>: Decodable {
    let totalCount: Int
    let nodes: [Node]
}

private struct ActivityNode: Decodable {
    let id: String
    let repository: Repository?
    let commits: Nodes<CommitNode>
    let latestOpinionatedReviews: Nodes<ReviewNode>
    let reviewRequests: Nodes<RequestNode>
    let reviewThreads: Counted<ThreadNode>
    let comments: Counted<CommentNode>
    let reviews: Nodes<ReviewTextNode>

    var reply: ActivityReply {
        let commit = commits.nodes.last?.commit
        let contexts = commit?.statusCheckRollup?.contexts
        let checks = contexts?.nodes.compactMap(\.check) ?? []
        let requested = reviewRequests.nodes.compactMap { $0.requestedReviewer?.name }
        let activity = PullRequestActivity(
            id: id,
            checks: checks,
            moreChecks: max(0, (contexts?.totalCount ?? 0) - checks.count),
            reviews: latestOpinionatedReviews.nodes.compactMap(\.review).filter { !requested.contains($0.login) },
            requested: requested,
            threads: reviewThreads.nodes.filter { !$0.isResolved }.map(\.thread),
            hasMoreThreads: reviewThreads.totalCount > reviewThreads.nodes.count,
            comments: comments.nodes.compactMap(\.comment) + reviews.nodes.compactMap(\.comment),
            hasMoreComments: comments.totalCount > comments.nodes.count,
        )
        return ActivityReply(
            activity: activity,
            repository: repository?.nameWithOwner,
            commit: commit?.oid,
            statusEnds: Dictionary(contexts?.nodes.compactMap(\.statusEnd) ?? []) { first, _ in first },
        )
    }
}

private struct CommitNode: Decodable {
    let commit: Commit
}

private struct Commit: Decodable {
    let oid: String?
    let statusCheckRollup: Rollup?
}

private struct Rollup: Decodable {
    let contexts: Counted<ContextNode>
}

/// `CheckRun` and `StatusContext` name the same idea differently. A kind GitHub adds later drops out of the list.
private struct ContextNode: Decodable {
    let typename: String
    let id: String?
    let name: String?
    let status: String?
    let conclusion: String?
    let isRequired: Bool?
    let detailsUrl: String?
    let url: String?
    let startedAt: Date?
    let completedAt: Date?
    let title: String?
    let checkSuite: CheckSuite?
    let context: String?
    let state: String?
    let targetUrl: String?
    let description: String?
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case id, name, status, conclusion, isRequired, detailsUrl, url, startedAt, completedAt, title, checkSuite
        case context, state, targetUrl, description, createdAt
    }

    var check: PullRequestCheck? {
        switch typename {
        case "CheckRun":
            guard let id, let name, let status else { return nil }
            return PullRequestCheck(
                id: id,
                name: name,
                outcome: CheckOutcome(status: status, conclusion: conclusion),
                isRequired: isRequired ?? false,
                detailsURL: detailsUrl.flatMap(URL.init(string:)),
                pageURL: url.flatMap(URL.init(string:)),
                source: checkSuite?.workflowRun?.workflow.name ?? checkSuite?.app?.name,
                summary: title.flatMap(Self.text),
                startedAt: startedAt,
                completedAt: completedAt,
            )
        case "StatusContext":
            guard let id, let context, let state else { return nil }
            // A status keeps only the time of its last state: the start while it runs, the end once done.
            let outcome = CheckOutcome(github: state)
            return PullRequestCheck(
                id: id,
                name: context,
                outcome: outcome,
                isRequired: isRequired ?? false,
                detailsURL: targetUrl.flatMap(URL.init(string:)),
                pageURL: nil,
                summary: description.flatMap(Self.text),
                startedAt: outcome == .running ? createdAt : nil,
                completedAt: outcome == .running ? nil : createdAt,
            )
        default:
            return nil
        }
    }

    var statusEnd: (String, Date)? {
        guard typename == "StatusContext", let id, let state, let createdAt, CheckOutcome(github: state) != .running else { return nil }
        return (id, createdAt)
    }

    private static func text(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct CheckSuite: Decodable {
    struct App: Decodable {
        let name: String
    }

    struct Run: Decodable {
        let workflow: App
    }

    let app: App?
    let workflowRun: Run?
}

private struct ReviewNode: Decodable {
    let author: Login?
    let state: String

    /// A comment-only review carries no verdict.
    var review: PullRequestReview? {
        guard let login = author?.login else { return nil }
        switch state {
        case "APPROVED": return PullRequestReview(login: login, verdict: .approved)
        case "CHANGES_REQUESTED": return PullRequestReview(login: login, verdict: .changesRequested)
        default: return nil
        }
    }
}

private struct RequestNode: Decodable {
    /// Null for a team or user this account cannot see.
    let requestedReviewer: Reviewer?
}

private struct Reviewer: Decodable {
    let login: String?
    let slug: String?

    var name: String? {
        login ?? slug
    }
}

private struct ThreadNode: Decodable {
    let id: String
    let isResolved: Bool
    let isOutdated: Bool
    let path: String
    let line: Int?
    let originalLine: Int?
    let subjectType: String?
    let comments: Nodes<ThreadComment>

    /// GitHub drops `line` once the code moved, so an outdated thread points at its original line.
    var thread: PullRequestThread {
        let comment = comments.nodes.first
        let isFileLevel = subjectType == "FILE"
        return PullRequestThread(
            id: id,
            path: path,
            line: isFileLevel ? nil : line ?? originalLine,
            isFileLevel: isFileLevel,
            author: comment?.author?.login,
            excerpt: comment.map { Self.firstLine(of: $0.bodyText) } ?? "",
            isOutdated: isOutdated,
            isByBot: comment?.author?.login == PullRequestQuery.botLogin,
            url: comment.flatMap { URL(string: $0.url) },
        )
    }

    private static func firstLine(of text: String) -> String {
        text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }
}

private struct ThreadComment: Decodable {
    let author: Login?
    let bodyText: String
    let url: String
}
