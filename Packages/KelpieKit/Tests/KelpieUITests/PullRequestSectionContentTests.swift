import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

private func check(_ name: String, _ outcome: CheckOutcome, isRequired: Bool = false) -> PullRequestCheck {
    PullRequestCheck(id: "C_\(name)", name: name, outcome: outcome, isRequired: isRequired, detailsURL: nil, pageURL: nil)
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

        #expect(shown.checks.map(\.text) == ["build", "unit"])
        #expect(shown.checks.map(\.tint) == [.red, .yellow])
        #expect(shown.folded.map(\.text) == ["lint", "e2e"])
        #expect(shown.foldedSummary == "1 passed, 1 skipped")
    }

    @Test(arguments: [
        ([CheckOutcome.passed, .passed, .passed], "3 passed"),
        ([.skipped, .skipped], "2 skipped"),
        ([.failing], nil),
    ] as [([CheckOutcome], String?)])
    func theFoldedLineCountsWhatItHides(outcomes: [CheckOutcome], summary: String?) {
        let checks = outcomes.enumerated().map { check("c\($0.offset)", $0.element) }

        #expect(content(checks: checks).foldedSummary == summary)
    }

    @Test func aRequiredCheckSaysSo() {
        #expect(content(checks: [check("deploy", .failing, isRequired: true)]).checks.first?.detail == "Required")
        #expect(content(checks: [check("deploy", .failing)]).checks.first?.detail == nil)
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
            "Sidebar.swift:42 · Octo",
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
