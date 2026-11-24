import Foundation
import KelpieCore
import KelpieEditor

enum PullRequestLink {
    /// A check, thread or comment opens only from the activity Kelpie fetched, so the socket never opens a URL it was handed.
    /// A number opens only a pull request of the space's task, as `IssuePullRequests` finds them.
    static func url(
        of space: Space,
        number: Int? = nil,
        item: PullRequestItem = .page,
        in workspace: Workspace,
        activities: PullRequestActivityRefresh = PullRequestActivityRefresh(),
        pullRequests: (ProjectID) -> [String: PullRequest],
    ) throws(CommandError) -> URL {
        guard let project = workspace.project(of: space), let branch = workspace.worktree(of: space)?.branch
        else { throw .invalidArguments("no pull request for this space") }
        let known = pullRequests(project)
        let found = number.map { number in IssuePullRequests.of(branch: branch, in: known).first { $0.number == number } } ?? known[branch]
        guard let pullRequest = found, let url = pullRequest.webURL else {
            throw .invalidArguments(number.map { "no pull request #\($0) for this space" } ?? "no pull request for this space")
        }
        let activity = activities.activities[pullRequest.id]
        switch item {
        case .page:
            return url
        case let .check(id):
            guard let check = activity?.checks.first(where: { $0.id == id }), let link = check.link(pullRequest: url) else {
                throw .invalidArguments("no such check on this pull request")
            }
            return link
        case let .thread(id):
            guard let thread = activity?.threads.first(where: { $0.id == id }) else { throw .invalidArguments("no such thread on this pull request") }
            guard let link = thread.link else { throw .invalidArguments("this thread has no GitHub link") }
            return link
        case let .comment(id, link):
            guard let comment = activity?.comments.first(where: { $0.id == id }) else { throw .invalidArguments("no such comment on this pull request") }
            return try self.link(link, in: comment, pullRequest: url)
        }
    }

    /// A link opens only when the comment's own markdown holds it, after the same rules that drew it.
    private static func link(_ link: String?, in comment: PullRequestComment, pullRequest: URL) throws(CommandError) -> URL {
        guard let link else {
            guard let page = GitHubLink.page(comment.url) else { throw .invalidArguments("this comment has no GitHub link") }
            return page
        }
        guard let found = CommentMarkdown.links(in: comment.body, base: pullRequest).first(where: { $0.absoluteString == link }) else {
            throw .invalidArguments("this comment has no such link")
        }
        return found
    }
}
