import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// Links as chips: what each kind reads as, with and without what Jira and GitHub answered, and the card a chip carries.
@MainActor
struct ReplyChipTests {
    private static let worker = TerminalID(rawValue: 7)

    private static func context() -> ReplyContext {
        var context = ReplyContext()
        context.names = [.init(text: "KEL-12", terminal: worker)]
        context.workers[worker] = .init(needsYou: false, jiraKey: "KEL-12", jiraStatus: "In Review")
        context.pullRequests = [.init(number: 412, path: "acme/kelpie/pull/412", status: "Checks pending")]
        return context
    }

    private func inline(_ text: String, context: ReplyContext = ReplyContext(), labelled: Bool = true) -> NSAttributedString {
        ReplyInline(context: context).attributed(text, labelled: labelled)
    }

    @Test func aPullRequestLinkReadsAsItsRepositoryNumberAndStatus() {
        let text = inline("See https://github.com/acme/kelpie/pull/412/files.", context: Self.context())

        #expect(text.string == "See \u{202F}kelpie#412\u{2009} · Checks pending.")
    }

    @Test(arguments: [
        ("https://acme.atlassian.net/browse/KEL-12", "KEL-12", "ticket"),
        ("https://acme.atlassian.net/jira/software/projects/KEL/boards/1?selectedIssue=KEL-7", "KEL-7", "ticket"),
        ("https://github.com/acme/kelpie/pull/412", "kelpie#412", "arrow.triangle.pull"),
        ("https://github.com/acme/kelpie/issues/7", "kelpie#7", "smallcircle.filled.circle"),
        ("https://github.com/acme/kelpie/commit/8f3a2c1d9e0b", "kelpie@8f3a2c1", "circle.and.line.horizontal"),
        ("https://github.com/acme/kelpie/blob/main/Sources/Reader.swift#L42", "Reader.swift:42", "doc.text"),
        ("https://acme.atlassian.net/wiki/spaces/ENG/pages/123/Release+Checklist", "Release Checklist", "doc.richtext"),
        ("https://example.com/docs/setup", "example.com/docs/setup", "globe"),
    ])
    func aLinkReadsAsWhatItPointsToWithTheIconOfItsKind(link: String, title: String, symbol: String) throws {
        let text = inline("See \(link) now")

        #expect(text.string == "See \u{202F}\(title)\u{2009} now")
        let chip = try #require(text.attribute(.replyChip, at: 4, effectiveRange: nil) as? ReplyChip)
        #expect(chip.symbol == symbol)
        #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil)
    }

    private static func jiraContext(status: String = "In Progress", category: IssueStatusCategory = .inProgress) -> ReplyContext {
        var context = ReplyContext()
        context.jiraSite = "acme.atlassian.net"
        context.jiraIssues = [JiraIssueKey("KEL-12")!: .init(summary: "Fix login timeout", status: status, category: category, icon: nil)]
        return context
    }

    @Test(arguments: [(IssueStatusCategory.toDo, StatusTint.gray), (.inProgress, .blue), (.done, .green)])
    func aJiraChipOnTheSiteShowsItsSummaryAndAStatusColouredByItsCategory(category: IssueStatusCategory, tint: StatusTint) throws {
        let text = inline("See https://acme.atlassian.net/browse/KEL-12 now", context: Self.jiraContext(status: "Doing", category: category))

        #expect(text.string == "See \u{202F}KEL-12 Fix login timeout\u{2009}\u{2009}Doing\u{2009}\u{2009} now")
        let key = (text.string as NSString).range(of: "KEL-12")
        let status = (text.string as NSString).range(of: "Doing")
        let chip = try #require(text.attribute(.replyChip, at: key.location, effectiveRange: nil) as? ReplyChip)
        #expect(text.attribute(.replyChip, at: status.location, effectiveRange: nil) as? ReplyChip === chip)
        #expect((text.attribute(.replyLozenge, at: status.location, effectiveRange: nil) as? ReplyLozenge)?.tint == tint)
        #expect(text.attribute(.link, at: key.location, effectiveRange: nil) != nil)
        #expect(text.attribute(.link, at: status.location, effectiveRange: nil) == nil)
    }

    @Test func aKeyJiraKnowsBecomesAChipThatOpensTheIssueOnTheSite() throws {
        let text = inline("Moved KEL-12 forward.", context: Self.jiraContext())

        #expect(text.string == "Moved \u{202F}KEL-12 Fix login timeout\u{2009}\u{2009}In Progress\u{2009}\u{2009} forward.")
        let link = try #require(text.attribute(.link, at: 7, effectiveRange: nil) as? URL)
        #expect(link.absoluteString == "https://acme.atlassian.net/browse/KEL-12")
    }

    @Test func aKeyOfAKnownProjectIsAskedForAndStaysTextUntilJiraKnowsIt() throws {
        let inline = ReplyInline(context: Self.jiraContext())
        let text = inline.attributed("Then **KEL-99** and UTF-8 and `KEL-12`.")

        #expect(text.string == "Then KEL-99 and UTF-8 and KEL-12.")
        #expect(try inline.links.contains(.jira(#require(JiraIssueKey("KEL-99")))))
        #expect(try !inline.links.contains(.jira(#require(JiraIssueKey("UTF-8")))))
        #expect(try !inline.links.contains(.jira(#require(JiraIssueKey("KEL-12")))))
        let bold = text.attribute(.font, at: 5, effectiveRange: nil) as? NSFont
        #expect(bold?.fontDescriptor.symbolicTraits.contains(.bold) == true)
    }

    @Test func aWorkersNameWinsOverTheSameKey() throws {
        var context = Self.context()
        context.jiraSite = "acme.atlassian.net"
        context.jiraIssues = Self.jiraContext().jiraIssues
        let text = inline("KEL-12 waits.", context: context, labelled: false)

        let link = try #require(text.attribute(.link, at: 1, effectiveRange: nil) as? URL)
        #expect(ReplyInline.worker(in: link) == Self.worker)
    }

    @Test func aJiraLinkOnAnotherSiteStaysOffline() {
        let text = inline("See https://other.atlassian.net/browse/KEL-12 now", context: Self.jiraContext())

        #expect(text.string == "See \u{202F}KEL-12\u{2009} now")
    }

    private static func gitHubContext() -> ReplyContext {
        var context = ReplyContext()
        context.gitHubItems = [
            GitHubNumber(owner: "acme", repository: "kelpie", number: 412): .init(
                kind: .pullRequest, title: "Add link chips", state: .merged, author: "alice", updated: nil, checks: .passed,
            ),
            GitHubNumber(owner: "acme", repository: "kelpie", number: 7): .init(
                kind: .issue, title: "Chips look flat", state: .open, author: "bob", updated: nil, checks: nil,
            ),
        ]
        return context
    }

    @Test(arguments: [
        ("https://github.com/acme/kelpie/pull/412", "kelpie#412 Add link chips", "Merged", StatusTint.purple),
        ("https://github.com/Acme/Kelpie/issues/7", "Kelpie#7 Chips look flat", "Open", .green),
    ])
    func aGitHubChipShowsItsTitleAndAStateColouredAsGitHubColoursIt(link: String, title: String, state: String, tint: StatusTint) {
        let text = inline("See \(link) now", context: Self.gitHubContext())

        #expect(text.string == "See \u{202F}\(title)\u{2009}\u{2009}\(state)\u{2009}\u{2009} now")
        let label = (text.string as NSString).range(of: state)
        #expect((text.attribute(.replyLozenge, at: label.location, effectiveRange: nil) as? ReplyLozenge)?.tint == tint)
    }

    @Test func aChipWithLiveDataCarriesTheCardItsHoverShowsAndAnOfflineChipNone() throws {
        var context = Self.gitHubContext()
        context.jiraSite = "acme.atlassian.net"
        context.jiraIssues = Self.jiraContext().jiraIssues
        let text = inline(
            "https://acme.atlassian.net/browse/KEL-12 https://github.com/acme/kelpie/pull/412 https://github.com/acme/kelpie/pull/9",
            context: context,
        )
        func card(at word: String) -> ReplyCard? {
            let location = (text.string as NSString).range(of: word).location
            return (text.attribute(.replyChip, at: location, effectiveRange: nil) as? ReplyChip)?.card
        }

        guard case let .jira(key, issue) = try #require(card(at: "KEL-12")) else {
            Issue.record("expected a Jira card")
            return
        }
        #expect(key.rawValue == "KEL-12")
        #expect(issue.summary == "Fix login timeout")
        guard case let .gitHub(reference, item) = try #require(card(at: "kelpie#412")) else {
            Issue.record("expected a GitHub card")
            return
        }
        #expect(reference == "acme/kelpie#412")
        #expect(item.title == "Add link chips")
        #expect(card(at: "kelpie#9") == nil)
    }

    @Test func aLinkToAnotherGitHubHostStaysOffline() {
        let text = inline("See https://github.acme.com/acme/kelpie/pull/412 now", context: Self.gitHubContext())

        #expect(text.string == "See \u{202F}kelpie#412\u{2009} now")
    }

    @Test func aChipMovesToTheNextLineWhole() throws {
        let text =
            NSMutableAttributedString(
                attributedString: inline("Some words before https://acme.atlassian.net/wiki/spaces/ENG/pages/1/Release+Checklist+For+November"),
            )
        let stack = TextStack(text, wrappingAt: 260)
        let view = stack.view(of: stack.pages[0])
        let layout = try #require(view.layoutManager)
        let chip = (text.string as NSString).range(of: "Release")
        let end = (text.string as NSString).range(of: "November")

        let first = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: chip.location), effectiveRange: nil)
        let last = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: NSMaxRange(end) - 1), effectiveRange: nil)
        #expect(first.minY == last.minY)
        #expect(first.minY > 0)
    }
}
