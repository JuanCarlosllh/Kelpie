import Foundation
@testable import KelpieCore
import Testing

struct ReplyLinksTests {
    private let names: [(String, TerminalID)] = [
        ("KEL-1", TerminalID(rawValue: 2)),
        ("test/readme", TerminalID(rawValue: 6)),
        ("terminal 3", TerminalID(rawValue: 3)),
    ]

    private func found(_ text: String) -> [String] {
        ReplyLinks.scan(text, names: names).map { link in
            let span = String(text[link.range])
            return switch link.kind {
            case let .worker(terminal): "worker \(terminal.rawValue): \(span)"
            case let .gitHub(url, reference): "github \(reference.repository) \(reference.item): \(url.absoluteString)"
            case let .jiraIssue(url, key): "jira \(key): \(url.absoluteString)"
            case let .confluence(_, title): "confluence: \(title)"
            case let .jiraKey(key): "key: \(key)"
            case let .web(url): "web: \(url.absoluteString)"
            }
        }
    }

    @Test func workersMatchAsWholeWordsInAnyCase() {
        #expect(found("KEL-1 and kel-12 wait, test/readme too, and Terminal 3.") == [
            "worker 2: KEL-1", "worker 6: test/readme", "worker 3: Terminal 3",
        ])
    }

    @Test func aPullRequestLinkKnowsItsNumberAndTrailingPunctuationStaysOut() {
        #expect(found("Opened https://github.com/acme/app/pull/412. See http://127.0.0.1:14319, too") == [
            "github app pullRequest(412): https://github.com/acme/app/pull/412", "web: http://127.0.0.1:14319",
        ])
    }

    @Test func aKeyIsAWholeWordOutsideLinksAndNames() {
        #expect(found("See OPS-7, KEL-1 and https://acme.atlassian.net/browse/OPS-8 on feature/OPS-9-fix or xOPS-10.") == [
            "key: OPS-7", "worker 2: KEL-1", "jira OPS-8: https://acme.atlassian.net/browse/OPS-8",
        ])
    }

    @Test func aNameInsideALinkIsNoMention() {
        #expect(found("https://example.com/test/readme") == ["web: https://example.com/test/readme"])
    }

    @Test func aLongLinkKeepsItsHostAndLastPart() throws {
        let issue = try #require(URL(string: "https://yourdomain.atlassian.net/browse/ACME-12345"))
        let deep = try #require(URL(string: "https://yourdomain.atlassian.net/jira/software/projects/ACME/boards/12"))

        #expect(ReplyLinks.title(of: issue) == "yourdomain.atlassian.net/browse/ACME-12345")
        #expect(ReplyLinks.title(of: deep) == "yourdomain.atlassian.net/…/12")
        #expect(try ReplyLinks.title(of: #require(URL(string: "http://127.0.0.1:14319/"))) == "127.0.0.1:14319")
    }
}
