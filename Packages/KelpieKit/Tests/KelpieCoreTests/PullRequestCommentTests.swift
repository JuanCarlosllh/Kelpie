import Foundation
import KelpieCore
import Testing

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func comment(_ id: String, by author: String = "ana", isBot: Bool = false, at minutes: Double = 0) -> PullRequestComment {
    PullRequestComment(
        id: id,
        author: author,
        isBot: isBot,
        avatarURL: nil,
        body: "Looks good",
        kind: .comment,
        createdAt: start.addingTimeInterval(minutes * 60),
        url: nil,
    )
}

private func activity(_ comments: [PullRequestComment]) -> PullRequestActivity {
    PullRequestActivity(
        id: "PR_7",
        checks: [],
        moreChecks: 0,
        reviews: [],
        requested: [],
        threads: [],
        hasMoreThreads: false,
        comments: comments,
    )
}

struct PullRequestCommentTests {
    struct AuthorCase: Sendable {
        let type: String?
        let login: String
        let isBot: Bool
    }

    /// GitHub reports apps as `Bot`, but service accounts such as svc-release-bot are plain users.
    @Test(arguments: [
        AuthorCase(type: "Bot", login: "octo-reviewer", isBot: true),
        AuthorCase(type: "User", login: "svc-release-bot", isBot: true),
        AuthorCase(type: "User", login: "Ana_Bot", isBot: true),
        AuthorCase(type: "User", login: "renovate[bot]", isBot: true),
        AuthorCase(type: "User", login: "abbot", isBot: false),
        AuthorCase(type: "User", login: "robotics", isBot: false),
        AuthorCase(type: "Mannequin", login: "old-account", isBot: false),
        AuthorCase(type: nil, login: "ghost", isBot: false),
    ])
    func aBotIsAnAppOrALoginWithABotSuffix(_ example: AuthorCase) {
        #expect(PullRequestComment.isBot(type: example.type, login: example.login) == example.isBot)
    }

    /// The narrow inspector shows the latest word first.
    @Test func commentsReadNewestFirst() {
        let comments = [comment("IC_1", at: 0), comment("IC_3", at: 20), comment("IC_2", at: 10)]

        #expect(activity(comments).orderedComments.map(\.id) == ["IC_3", "IC_2", "IC_1"])
    }

    /// Two posts in the same second must not swap places on a refresh.
    @Test func commentsAtTheSameTimeKeepTheirOrderByID() {
        let comments = [comment("IC_2"), comment("IC_1")]

        #expect(activity(comments).orderedComments.map(\.id) == ["IC_1", "IC_2"])
    }

    @Test func eachAudienceKeepsItsOwnComments() {
        let comments = [comment("IC_1"), comment("IC_2", by: "octo-reviewer", isBot: true), comment("IC_3", by: "svc-release-bot", isBot: true)]

        #expect(comments.filter(CommentAudience.all.includes).map(\.id) == ["IC_1", "IC_2", "IC_3"])
        #expect(comments.filter(CommentAudience.humans.includes).map(\.id) == ["IC_1"])
        #expect(comments.filter(CommentAudience.bots.includes).map(\.id) == ["IC_2", "IC_3"])
    }

    /// The selector's counts add up, so no comment is ever in neither tab.
    @Test func peopleAndBotsTogetherAreAll() {
        let comments = [comment("IC_1"), comment("IC_2", isBot: true), comment("IC_3"), comment("IC_4", isBot: true)]
        let count = { (audience: CommentAudience) in comments.filter(audience.includes).count }

        #expect(count(.humans) + count(.bots) == count(.all))
    }

    @Test func anActivityWithoutCommentsSaysSo() {
        let empty = PullRequestActivity(id: "PR_7", checks: [], moreChecks: 0, reviews: [], requested: [], threads: [], hasMoreThreads: false)

        #expect(empty.comments.isEmpty)
        #expect(!empty.hasMoreComments)
        #expect(empty.emoji.isEmpty)
    }
}
