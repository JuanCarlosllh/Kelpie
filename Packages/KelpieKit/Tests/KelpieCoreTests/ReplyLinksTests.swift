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
            case let .pullRequest(url, number): "pr \(number): \(url.absoluteString)"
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
            "pr 412: https://github.com/acme/app/pull/412", "web: http://127.0.0.1:14319",
        ])
    }

    @Test func aNameInsideALinkIsNoMention() {
        #expect(found("https://example.com/test/readme") == ["web: https://example.com/test/readme"])
    }
}
