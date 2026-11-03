import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

private let noon = Date(timeIntervalSince1970: 1_793_880_000)

private func comment(
    _ id: String,
    by author: String = "ana",
    isBot: Bool = false,
    kind: PullRequestComment.Kind = .comment,
    minutesAgo: Double = 0,
    avatar: String? = nil,
) -> PullRequestComment {
    PullRequestComment(
        id: id,
        author: author,
        isBot: isBot,
        avatarURL: avatar.flatMap(URL.init(string:)),
        body: "Body of \(id)",
        kind: kind,
        createdAt: noon.addingTimeInterval(-minutesAgo * 60),
        url: nil,
    )
}

private func content(_ comments: [PullRequestComment], audience: CommentAudience = .all, hasMore: Bool = false) -> PullRequestCommentsContent {
    PullRequestCommentsContent(
        PullRequestActivity(
            id: "PR_7",
            checks: [],
            moreChecks: 0,
            reviews: [],
            requested: [],
            threads: [],
            hasMoreThreads: false,
            comments: comments,
            hasMoreComments: hasMore,
        ),
        audience: audience,
    )
}

private let twoBots = [
    comment("IC_1", by: "octo-reviewer", isBot: true, minutesAgo: 30),
    comment("IC_2", by: "svc-release-bot", isBot: true, minutesAgo: 10),
]

struct PullRequestCommentsContentTests {
    /// The selector reads as Orca's: each audience with how many comments it holds.
    @Test func tabsCountEachAudience() {
        #expect(content(twoBots).tabs.map(\.title) == ["All 2", "Humans 0", "Bots 2"])
        #expect(content(twoBots).tabs.map(\.audience) == [.all, .humans, .bots])
    }

    @Test func cardsAreNewestFirstAndKeepOnlyTheAudience() {
        let comments = twoBots + [comment("PRR_1", by: "ben", kind: .approval, minutesAgo: 20)]

        #expect(content(comments).cards.map(\.id) == ["IC_2", "PRR_1", "IC_1"])
        #expect(content(comments, audience: .humans).cards.map(\.id) == ["PRR_1"])
        #expect(content(comments, audience: .bots).cards.map(\.id) == ["IC_2", "IC_1"])
    }

    /// The line under the author says who wrote it and what a review decided, and is absent for a plain comment by a person.
    @Test(arguments: [
        (comment("C_1"), nil),
        (comment("C_1", kind: .approval), "Approved"),
        (comment("C_1", kind: .changeRequest), "Changes requested"),
        (comment("C_1", kind: .review), "Reviewed"),
        (comment("C_1", isBot: true), "Bot"),
        (comment("C_1", isBot: true, kind: .approval), "Bot · Approved"),
    ] as [(PullRequestComment, String?)])
    func theDetailSaysWhoAndWhatAReviewDecided(comment: PullRequestComment, detail: String?) {
        #expect(content([comment]).cards.first?.detail == detail)
    }

    /// Avatars load only from GitHub's avatar host, so a comment can never make Kelpie fetch another server.
    @Test(arguments: [
        ("https://avatars.githubusercontent.com/u/2?s=48&v=4", "https://avatars.githubusercontent.com/u/2?s=48&v=4"),
        ("http://avatars.githubusercontent.com/u/2", nil),
        ("https://tracker.example/pixel.png", nil),
        ("https://avatars.githubusercontent.com.evil.example/u/2", nil),
        (nil, nil),
    ] as [(String?, String?)])
    func avatarsComeOnlyFromGitHub(avatar: String?, shown: String?) {
        #expect(content([comment("C_1", avatar: avatar)]).cards.first?.avatarURL?.absoluteString == shown)
    }

    @Test func anEmptyAudienceSaysSo() {
        #expect(content(twoBots, audience: .humans).empty == "No comments from people")
        #expect(content([comment("C_1")], audience: .bots).empty == "No comments from bots")
        #expect(content(twoBots).empty == nil)
    }

    @Test func olderCommentsOnGitHubAreMentioned() {
        #expect(content(twoBots, hasMore: true).more == "Older comments on GitHub")
        #expect(content(twoBots).more == nil)
    }

    @Test(arguments: [
        (0, "now"),
        (-30, "now"),
        (59, "now"),
        (300, "5m ago"),
        (10800, "3h ago"),
        (172_800, "2d ago"),
        (2_505_600, "29d ago"),
    ] as [(TimeInterval, String)])
    func ageReadsShortAndPlain(secondsAgo: TimeInterval, text: String) {
        #expect(PullRequestCommentsContent.age(of: noon.addingTimeInterval(-secondsAgo), now: noon) == text)
    }

    /// After a month a count of days is harder to read than the date.
    @Test func anOldCommentShowsItsDate() throws {
        let october30 = try Date("2026-10-30T12:00:00Z", strategy: .iso8601)
        let lastYear = try Date("2025-10-30T12:00:00Z", strategy: .iso8601)
        let now = try Date("2026-12-15T12:00:00Z", strategy: .iso8601)

        #expect(PullRequestCommentsContent.age(of: october30, now: now) == "Oct 30")
        #expect(PullRequestCommentsContent.age(of: lastYear, now: now) == "Oct 30, 2025")
    }
}
