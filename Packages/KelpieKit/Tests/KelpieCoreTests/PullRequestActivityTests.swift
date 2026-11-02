import Foundation
import KelpieCore
import Testing

private let pullRequest = URL(string: "https://github.com/acme/app/pull/7")!

private func check(_ name: String, _ outcome: CheckOutcome, id: String? = nil, details: String? = nil, page: String? = nil) -> PullRequestCheck {
    PullRequestCheck(
        id: id ?? name,
        name: name,
        outcome: outcome,
        isRequired: false,
        detailsURL: details.flatMap(URL.init(string:)),
        pageURL: page.flatMap(URL.init(string:)),
    )
}

private func thread(url: String?) -> PullRequestThread {
    PullRequestThread(
        id: "T_1",
        path: "Sources/App.swift",
        line: 3,
        isFileLevel: false,
        author: "ana",
        excerpt: "Rename this",
        isOutdated: false,
        isByBot: false,
        url: url.flatMap(URL.init(string:)),
    )
}

private func activity(_ checks: [PullRequestCheck]) -> PullRequestActivity {
    PullRequestActivity(id: "PR_7", checks: checks, moreChecks: 0, reviews: [], requested: [], threads: [], hasMoreThreads: false)
}

struct PullRequestActivityTests {
    /// The checks that need attention sit at the top, so a long green list never hides a red one.
    @Test func failingChecksComeFirstThenRunningThenPassedThenSkipped() {
        let checks = [check("b", .passed), check("z", .failing), check("a", .running), check("c", .skipped), check("a", .failing)]

        #expect(activity(checks).orderedChecks.map { "\($0.outcome.rawValue) \($0.name)" } == [
            "failing a", "failing z", "running a", "passed b", "skipped c",
        ])
    }

    @Test func namesSortAsPeopleReadNumbers() {
        let checks = [check("test 10", .passed), check("test 2", .passed), check("Lint", .passed)]

        #expect(activity(checks).orderedChecks.map(\.name) == ["Lint", "test 2", "test 10"])
    }

    /// Matrix jobs share a name, and a refresh must not swap their rows.
    @Test func sameNamedChecksKeepTheirOrderByID() {
        let checks = [check("build", .passed, id: "CR_2"), check("build", .passed, id: "CR_1")]

        #expect(activity(checks).orderedChecks.map(\.id) == ["CR_1", "CR_2"])
    }

    struct LinkCase: Sendable {
        let details: String?
        let page: String?
        let opens: String
    }

    @Test(arguments: [
        LinkCase(details: "https://app.circleci.com/pipelines/1", page: "https://github.com/acme/app/runs/9", opens: "https://app.circleci.com/pipelines/1"),
        LinkCase(details: "http://ci.example/1", page: "https://github.com/acme/app/runs/9", opens: "https://github.com/acme/app/runs/9"),
        LinkCase(details: "javascript:alert(1)", page: nil, opens: "https://github.com/acme/app/pull/7/checks"),
        LinkCase(details: nil, page: "https://ci.example/runs/9", opens: "https://github.com/acme/app/pull/7/checks"),
        LinkCase(details: nil, page: nil, opens: "https://github.com/acme/app/pull/7/checks"),
    ])
    func aCheckOpensItsCIPageOnlyOverHTTPSAndOtherwiseGitHub(_ example: LinkCase) {
        let link = check("build", .failing, details: example.details, page: example.page).link(pullRequest: pullRequest)

        #expect(link?.absoluteString == example.opens)
    }

    @Test(arguments: [
        ("https://github.com/acme/app/pull/7#discussion_r1", "https://github.com/acme/app/pull/7#discussion_r1"),
        ("http://github.com/acme/app/pull/7#discussion_r1", nil),
        ("https://github.example/acme/app/pull/7", nil),
        (nil, nil),
    ] as [(String?, String?)])
    func aThreadOpensOnlyOnGitHub(url: String?, expected: String?) {
        #expect(thread(url: url).link?.absoluteString == expected)
    }
}
