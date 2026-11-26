import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func check(
    _ name: String,
    _ outcome: CheckOutcome,
    isRequired: Bool = false,
    source: String? = nil,
    summary: String? = nil,
    from started: TimeInterval? = nil,
    to completed: TimeInterval? = nil,
) -> PullRequestCheck {
    PullRequestCheck(
        id: "C_\(name)",
        name: name,
        outcome: outcome,
        isRequired: isRequired,
        detailsURL: nil,
        pageURL: nil,
        source: source,
        summary: summary,
        startedAt: started.map(start.addingTimeInterval),
        completedAt: completed.map(start.addingTimeInterval),
    )
}

struct SummaryCase: Sendable {
    let outcomes: [CheckOutcome]
    let text: String
    let detail: String?
    let symbol: String
    let tint: StatusTint
}

private func thread(
    _ id: String,
    path: String = "Sources/App/Sidebar.swift",
    line: Int? = 42,
    isFileLevel: Bool = false,
    author: String? = "ana",
    isOutdated: Bool = false,
    isByBot: Bool = false,
) -> PullRequestThread {
    PullRequestThread(
        id: id,
        path: path,
        line: line,
        isFileLevel: isFileLevel,
        author: author,
        excerpt: "Consider extracting the row",
        isOutdated: isOutdated,
        isByBot: isByBot,
        url: nil,
    )
}

private func content(
    checks: [PullRequestCheck] = [],
    moreChecks: Int = 0,
    reviews: [PullRequestReview] = [],
    requested: [String] = [],
    threads: [PullRequestThread] = [],
    hasMoreThreads: Bool = false,
) -> PullRequestSectionContent {
    PullRequestSectionContent(PullRequestActivity(
        id: "PR_7",
        checks: checks,
        moreChecks: moreChecks,
        reviews: reviews,
        requested: requested,
        threads: threads,
        hasMoreThreads: hasMoreThreads,
    ))
}

struct PullRequestSectionContentTests {
    /// Only the checks that need attention take a row each, so a pull request with dozens of checks stays short.
    @Test func failingAndRunningChecksAreRowsAndTheRestFold() {
        let shown = content(checks: [check("lint", .passed), check("unit", .running), check("e2e", .skipped), check("build", .failing)])

        #expect(shown.checks.map(\.row.text) == ["build", "unit"])
        #expect(shown.checks.map(\.row.tint) == [.red, .yellow])
        #expect(shown.folded.map(\.row.text) == ["lint", "e2e"])
        #expect(shown.checks.allSatisfy { $0.count == nil && $0.members.isEmpty })
    }

    /// Checks of one CI share their first word, so each family takes one row instead of one per job.
    @Test func checksSharingTheirFirstWordFoldIntoOneGroup() {
        let shown = content(checks: [
            check("ci/circleci: install", .passed),
            check("ci/circleci: static-analysis", .passed),
            check("Codacy Static Code Analysis", .passed),
            check("Codacy Diff Coverage", .passed),
            check("Aqua scanner", .passed),
            check("ci_on_pr", .passed),
        ])

        let entries = Dictionary(uniqueKeysWithValues: shown.folded.map { ($0.row.text, $0.members.map(\.text)) })
        #expect(entries == [
            "ci/circleci": ["install", "static-analysis"],
            "Codacy": ["Diff Coverage", "Static Code Analysis"],
            "Aqua scanner": [],
            "ci_on_pr": [],
        ])
    }

    /// The header reads like the summary for its family: worst outcome, passed over all, what is left and how long it took.
    @Test func aGroupHeaderCountsAndTimesItsChecks() throws {
        let shown = content(checks: [
            check("test unit", .passed, from: 0, to: 60),
            check("test e2e", .failing, from: 5, to: 300),
            check("test lint", .skipped),
            check("build", .passed, from: 0, to: 30),
        ])

        let group = try #require(shown.checks.first)
        #expect(shown.checks.count == 1)
        #expect(group.row.text == "test")
        #expect(group.count == "1/3")
        #expect(group.row.detail == "1 failing, 1 skipped")
        #expect(group.row.symbol == "xmark.circle")
        #expect(group.row.tint == .red)
        #expect(group.row.elapsed == .took("5m 0s"))
        #expect(group.members.map(\.text) == ["e2e", "unit", "lint"])
    }

    @Test func aGroupStillRunningCountsFromItsFirstStart() throws {
        let group = try #require(content(checks: [
            check("ci/circleci: install", .passed, from: 0, to: 30),
            check("ci/circleci: tests", .running, from: 10),
        ]).checks.first)

        #expect(group.row.elapsed == .since(start))
        #expect(group.count == "1/2")
    }

    /// Codacy posts each check at once, so the gap between its posts is no time the checks took.
    @Test func checksPostedAtOnceAddNoTimeToTheirGroup() {
        let instant = content(checks: [check("Codacy Diff", .passed, from: 396, to: 396), check("Codacy Static", .passed, from: 0, to: 0)])
        let mixed = content(checks: [check("Codacy Diff", .passed, from: 300, to: 300), check("Codacy Static", .passed, from: 0, to: 60)])

        #expect(instant.folded.first?.row.elapsed == nil)
        #expect(instant.overview?.elapsed == nil)
        #expect(mixed.folded.first?.row.elapsed == .took("1m 0s"))
    }

    /// A family with a check to look at stays in view, and a family that passed folds with the rest.
    @Test func aGroupStaysInViewWhileOneOfItsChecksNeedsAttention() {
        let shown = content(checks: [
            check("ci/circleci: install", .passed),
            check("ci/circleci: tests", .running),
            check("Codacy Coverage", .passed),
            check("Codacy Diff", .skipped),
        ])

        #expect(shown.checks.map(\.row.text) == ["ci/circleci"])
        #expect(shown.folded.map(\.row.text) == ["Codacy"])
        #expect(shown.folded.first?.row.tint == .green)
    }

    /// The row in a group drops the shared word, and its help still names the whole check.
    @Test func aCheckNamedOnlyByTheSharedWordKeepsItsName() throws {
        let group = try #require(content(checks: [check("lint:", .failing), check("lint: docs", .passed)]).checks.first)

        #expect(group.row.text == "lint")
        #expect(group.members.map(\.text) == ["lint:", "docs"])
        #expect(group.members.last?.help == "lint: docs")
    }

    /// A source or summary that every check in a group repeats says nothing about one of them, so only the help keeps it.
    @Test func aGroupHidesTheSourceAndSummaryAllItsChecksShare() {
        let shown = content(checks: [
            check("ci/circleci: install", .passed, isRequired: true, summary: "Your tests passed on CircleCI!"),
            check("ci/circleci: lint", .passed, summary: "Your tests passed on CircleCI!"),
            check("Codacy Diff", .passed, source: "Codacy Production", summary: "99% diff coverage"),
            check("Codacy Static", .passed, source: "Codacy Production", summary: "Up to standards"),
        ])
        let members = Dictionary(uniqueKeysWithValues: shown.folded.map { ($0.row.text, $0.members) })

        #expect(members["ci/circleci"]?.map(\.detail) == ["Required", nil])
        #expect(members["Codacy"]?.map(\.detail) == ["99% diff coverage", "Up to standards"])
        #expect(members["ci/circleci"]?.last?.help == "ci/circleci: lint\nYour tests passed on CircleCI!")
    }

    @Test func aFirstWordOfPunctuationAloneMakesNoGroup() {
        let shown = content(checks: [check("- build", .passed), check("- test", .passed)])

        #expect(shown.folded.map(\.row.text) == ["- build", "- test"])
    }

    /// The worst outcome sets the icon, and the count reads at a glance how far the run got.
    @Test(arguments: [
        SummaryCase(outcomes: [.passed, .passed, .passed], text: "3/3 passed", detail: nil, symbol: "checkmark.circle.fill", tint: .green),
        SummaryCase(
            outcomes: [.passed, .failing, .running, .skipped],
            text: "1/4 passed",
            detail: "1 failing, 1 running, 1 skipped",
            symbol: "xmark.circle.fill",
            tint: .red,
        ),
        SummaryCase(outcomes: [.passed, .running], text: "1/2 passed", detail: "1 running", symbol: "clock.fill", tint: .yellow),
        SummaryCase(outcomes: [.skipped, .skipped], text: "0/2 passed", detail: "2 skipped", symbol: "minus.circle.fill", tint: .gray),
    ])
    func theSummaryCountsPassedChecksOverAll(expected: SummaryCase) throws {
        let checks = expected.outcomes.enumerated().map { check("c\($0.offset)", $0.element) }

        let overview = try #require(content(checks: checks).overview)

        #expect(overview.text == expected.text)
        #expect(overview.detail == expected.detail)
        #expect(overview.symbol == expected.symbol)
        #expect(overview.tint == expected.tint)
    }

    @Test func noChecksNoSummary() {
        #expect(content().overview == nil)
    }

    /// The bar follows the rows: failing first, then running, passed and skipped.
    @Test func theBarHasOneSegmentPerOutcome() {
        let checks = [check("a", .passed), check("b", .passed), check("c", .failing), check("d", .skipped)]

        #expect(content(checks: checks).overview?.segments == [
            .init(tint: .red, count: 1), .init(tint: .green, count: 2), .init(tint: .gray, count: 1),
        ])
    }

    /// Checks run side by side, so the run took from the first start to the last end, not the sum.
    @Test func theSummaryTimesTheWholeRun() {
        let checks = [check("a", .passed, from: 7, to: 84), check("b", .failing, from: 0, to: 577), check("c", .passed, to: 300)]

        #expect(content(checks: checks).overview?.elapsed == .took("9m 37s"))
    }

    @Test func aRunStillGoingCountsFromItsFirstStart() {
        let checks = [check("a", .passed, from: 0, to: 30), check("b", .running, from: 10)]

        #expect(content(checks: checks).overview?.elapsed == .since(start))
    }

    /// Commit statuses keep only their end, so a run of statuses alone has no start to count from.
    @Test func aRunWithoutAStartHasNoTime() {
        #expect(content(checks: [check("a", .passed, to: 30)]).overview?.elapsed == nil)
    }

    @Test func aCheckRowSaysWhereItRanWhatItFoundAndHowLongItTook() throws {
        let failing = check("unit", .failing, isRequired: true, source: "CI", summary: "3 tests failed", from: 0, to: 84)

        let row = try #require(content(checks: [failing]).checks.first?.row)

        #expect(row.detail == "Required · CI · 3 tests failed")
        #expect(row.elapsed == .took("1m 24s"))
    }

    @Test func aRunningCheckRowCountsFromItsStart() {
        #expect(content(checks: [check("unit", .running, from: 10)]).checks.first?.row.elapsed == .since(start.addingTimeInterval(10)))
    }

    @Test func aRequiredCheckSaysSo() {
        #expect(content(checks: [check("deploy", .failing, isRequired: true)]).checks.first?.row.detail == "Required")
        #expect(content(checks: [check("deploy", .failing)]).checks.first?.row.detail == nil)
    }

    /// A check an app posts at once takes no time worth showing.
    @Test(arguments: [
        (0.4, nil),
        (37, "37s"),
        (577, "9m 37s"),
        (3725, "1h 2m"),
    ] as [(TimeInterval, String?)])
    func durationsReadLikeGitHub(seconds: TimeInterval, text: String?) {
        #expect(PullRequestSectionContent.took(seconds) == text)
    }

    @Test func checksBeyondTheListPointToGitHub() {
        #expect(content(moreChecks: 3).moreChecks == "3 more on GitHub")
        #expect(content().moreChecks == nil)
    }

    @Test func reviewersShowTheirVerdictThenTheOnesStillAsked() {
        let shown = content(
            reviews: [PullRequestReview(login: "ben", verdict: .approved), PullRequestReview(login: "dara", verdict: .changesRequested)],
            requested: ["platform"],
        )

        #expect(shown.reviews.map(\.text) == ["ben", "dara", "platform"])
        #expect(shown.reviews.map(\.detail) == ["Approved", "Changes requested", "Requested"])
        #expect(shown.reviews.map(\.tint) == [.green, .orange, .blue])
    }

    @Test func aThreadReadsFileLineAndAuthor() {
        let row = content(threads: [thread("T_1")]).threads[0]

        #expect(row.text == "Sidebar.swift:42 · ana")
        #expect(row.detail == "Consider extracting the row")
        #expect(row.help == "Sources/App/Sidebar.swift")
    }

    @Test func botOutdatedAndFileThreadsAreMarked() {
        let rows = content(threads: [
            thread("T_1", isByBot: true),
            thread("T_2", isOutdated: true),
            thread("T_3", path: "README.md", line: nil, isFileLevel: true),
            thread("T_4", author: nil),
        ]).threads

        #expect(rows.map(\.text) == [
            "Sidebar.swift:42 · ana · bot",
            "Sidebar.swift:42 · ana · outdated",
            "README.md · ana · file",
            "Sidebar.swift:42 · ghost",
        ])
    }

    @Test func threadsBeyondTheListPointToGitHub() {
        #expect(content(hasMoreThreads: true).moreThreads == "More threads on GitHub")
        #expect(content().moreThreads == nil)
    }
}
