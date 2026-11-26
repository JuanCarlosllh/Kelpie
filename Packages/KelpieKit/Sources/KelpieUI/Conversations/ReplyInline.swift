import AppKit
import KelpieCore

/// Inline markdown, then the spans `ReplyLinks` finds restyled as chips. Code spans keep their text.
/// It records the links it met, so new data for one of them lays out only the texts that hold it.
final class ReplyInline {
    private static let workerScheme = "kelpie-worker"
    /// Text without any of these holds no inline markdown, so it skips the parser.
    private static let markup = CharacterSet(charactersIn: "*_`[]~\\<&")

    let context: ReplyContext
    private(set) var links: Set<ReplyContext.LinkKey> = []
    private lazy var projects = context.jiraProjects

    init(context: ReplyContext) {
        self.context = context
    }

    static func worker(in url: URL) -> TerminalID? {
        guard url.scheme == workerScheme, let number = url.host.flatMap(Int.init) else { return nil }
        return TerminalID(rawValue: number)
    }

    /// Only the first mention of a worker says its status, and `labelled` false, as in a table, says none.
    func attributed(_ text: String, font: NSFont = ReplyStyle.body, colour: NSColor = .labelColor, labelled: Bool = true) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        if text.rangeOfCharacter(from: Self.markup) == nil {
            result.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: colour]))
        } else {
            let parsed = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
            for run in parsed.runs {
                result.append(NSAttributedString(string: String(parsed[run.range].characters), attributes: attributes(of: run, font: font, colour: colour)))
            }
        }
        addChips(to: result, font: font, labelled: labelled)
        result.mutableString.replaceOccurrences(of: "\n", with: "\u{2028}", range: NSRange(location: 0, length: result.length))
        return result
    }

    private func attributes(of run: AttributedString.Runs.Run, font: NSFont, colour: NSColor) -> [NSAttributedString.Key: Any] {
        let intent = run.inlinePresentationIntent ?? []
        var attributes: [NSAttributedString.Key: Any] = [.font: ReplyStyle.font(font, intent), .foregroundColor: colour]
        if intent.contains(.code) { attributes[.replyCode] = true }
        if intent.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if let link = run.link { attributes[.link] = link }
        return attributes
    }

    private func addChips(to text: NSMutableAttributedString, font: NSFont, labelled: Bool) {
        let plain = text.string
        let links = ReplyLinks.scan(plain, names: context.names.map { ($0.text, $0.terminal) })
        guard !links.isEmpty else { return }
        var mentioned: Set<TerminalID> = []
        let firsts = links.map { link in
            guard labelled, case let .worker(terminal) = link.kind else { return false }
            return mentioned.insert(terminal).inserted
        }
        for (link, first) in zip(links, firsts).reversed() {
            let range = NSRange(link.range, in: plain)
            var isCode = false
            text.enumerateAttribute(.replyCode, in: range) { value, _, stop in
                if value != nil {
                    isCode = true
                    stop.pointee = true
                }
            }
            guard !isCode, let chip = chip(link.kind, text: String(plain[link.range]), font: font, labelled: first) else { continue }
            text.replaceCharacters(in: range, with: chip)
        }
    }

    /// Nil leaves the text as it was, as a key Jira does not know yet does.
    private func chip(_ kind: ReplyLink.Kind, text: String, font: NSFont, labelled: Bool) -> NSAttributedString? {
        switch kind {
        case let .worker(terminal): return worker(terminal, text: text, font: font, labelled: labelled)
        case let .jiraKey(key): return jiraKey(key, font: font)
        case let .gitHub(url, reference):
            return gitHub(url, reference, font: font)
        case let .jiraIssue(url, key): return jiraIssue(url, key: key, font: font)
        case .confluence, .web: break
        }
        guard let url = kind.url else { return NSAttributedString(string: text) }
        return link(url, title: ReplyLinks.title(of: kind) ?? text, font: font, fill: ReplyStyle.chipFill, symbol: kind.symbol)
    }

    private func worker(_ terminal: TerminalID, text: String, font: NSFont, labelled: Bool) -> NSAttributedString {
        guard let row = context.workers[terminal], let url = URL(string: "\(Self.workerScheme)://\(terminal.rawValue)") else {
            return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        }
        let strong = ReplyStyle.font(font, .stronglyEmphasized)
        let chip = link(url, title: text, font: strong, fill: row.needsYou ? ReplyStyle.attentionChipFill : ReplyStyle.chipFill)
        if !labelled {
            return chip
        } else if row.needsYou {
            chip.append(Self.suffix("needs you", font: strong, colour: ReplyStyle.attention))
        } else if let key = row.jiraKey, let status = row.jiraStatus, text.caseInsensitiveCompare(key) == .orderedSame {
            chip.append(Self.suffix(status, font: strong, colour: .secondaryLabelColor))
        }
        return chip
    }

    /// A key of a project Jira confirmed is asked about, and becomes the issue's chip once Jira knows it.
    /// A key of any other project only waits for its project, so look-alikes such as UTF-8 cost no request.
    private func jiraKey(_ key: JiraIssueKey, font: NSFont) -> NSAttributedString? {
        guard let site = context.jiraSite else { return nil }
        guard projects.contains(key.project) else {
            links.insert(.jiraProject(key.project))
            return nil
        }
        links.insert(.jira(key))
        guard context.jiraIssues[key] != nil, let url = URL(string: "https://\(site)/browse/\(key.rawValue)") else { return nil }
        return jiraIssue(url, key: key, font: font)
    }

    /// A link on the site holds its key, so the issue's data lays it out again. With data it reads as key, summary and status.
    private func jiraIssue(_ url: URL, key: JiraIssueKey, font: NSFont) -> NSAttributedString {
        let symbol = ReplyLink.Kind.jiraIssue(url, key).symbol
        guard let site = context.jiraSite, url.host?.lowercased() == site.lowercased() else {
            return link(url, title: key.rawValue, font: font, fill: ReplyStyle.chipFill, symbol: symbol)
        }
        links.insert(.jira(key))
        guard let issue = context.jiraIssues[key] else { return link(url, title: key.rawValue, font: font, fill: ReplyStyle.chipFill, symbol: symbol) }
        let chip = link(
            url,
            title: "\(key.rawValue) \(Self.shortened(issue.summary))",
            font: font,
            fill: ReplyStyle.chipFill,
            symbol: symbol,
            image: issue.icon,
            card: .jira(key, issue),
        )
        chip.addAttribute(.font, value: ReplyStyle.font(font, .stronglyEmphasized), range: NSRange(location: 1, length: (key.rawValue as NSString).length))
        appendLozenge(issue.status, tint: issue.category.statusTint, to: chip)
        return chip
    }

    private static let summaryLength = 40

    private static func shortened(_ title: String) -> String {
        title.count > summaryLength ? title.prefix(summaryLength - 1) + "…" : title
    }

    /// The status joins the chip's pill but not its link, so it keeps its own colour.
    private func appendLozenge(_ status: String, tint: StatusTint, to chip: NSMutableAttributedString) {
        guard let pill = chip.attribute(.replyChip, at: 0, effectiveRange: nil) else { return }
        chip.append(NSAttributedString(string: "\u{2009}\(status)\u{2009}", attributes: [
            .font: ReplyStyle.lozenge, .foregroundColor: ReplyStyle.ink(tint), .replyChip: pill, .replyLozenge: ReplyLozenge(tint: tint),
        ]))
        chip.append(NSAttributedString(string: "\u{2009}", attributes: [.font: ReplyStyle.lozenge, .replyChip: pill]))
    }

    /// A pull request or an issue on github.com holds its number, so its data lays it out again, and once GitHub answered
    /// it reads as reference, title and state. A worker's pull request also says its status.
    private func gitHub(_ url: URL, _ reference: GitHubReference, font: NSFont) -> NSAttributedString {
        let kind = ReplyLink.Kind.gitHub(url, reference)
        let title = ReplyLinks.title(of: kind) ?? url.absoluteString
        guard let number = reference.number else { return link(url, title: title, font: font, fill: ReplyStyle.chipFill, symbol: kind.symbol) }
        let known = knownPullRequest(reference)
        let isGitHub = url.host?.lowercased() == "github.com"
        if isGitHub { links.insert(.gitHub(number)) }
        let item = isGitHub ? context.gitHubItems[number] : nil
        let card = item.map { ReplyCard.gitHub("\(reference.owner)/\(reference.repository)#\(number.number)", $0) }
        let chip = link(
            url,
            title: item.map { "\(title) \(Self.shortened($0.title))" } ?? title,
            font: font,
            fill: ReplyStyle.chipFill,
            symbol: kind.symbol,
            card: card,
        )
        let strong = ReplyStyle.font(font, .stronglyEmphasized)
        chip.addAttribute(.font, value: strong, range: NSRange(location: 1, length: (title as NSString).length))
        if let item { appendLozenge(item.stateLabel, tint: item.stateTint, to: chip) }
        if let known { chip.append(Self.suffix(known.status, font: strong, colour: .secondaryLabelColor)) }
        return chip
    }

    private func knownPullRequest(_ reference: GitHubReference) -> ReplyContext.KnownPullRequest? {
        guard case let .pullRequest(number) = reference.item else { return nil }
        let path = "\(reference.owner)/\(reference.repository)/pull/\(number)"
        links.insert(.pullRequest(path))
        return context.pullRequests.first { $0.number == number && $0.path == path }
    }

    /// The space that opens a chip never breaks, so a chip at the start of a line leaves no tinted gap on the line before.
    /// It widens to make room for the chip's symbol, which the layout manager draws there, so a copy holds no picture.
    private func link(
        _ url: URL, title: String, font: NSFont, fill: NSColor, symbol: String? = nil, image: NSImage? = nil, card: ReplyCard? = nil,
    ) -> NSMutableAttributedString {
        let chip = NSMutableAttributedString(
            string: "\u{202F}\(title)\u{2009}",
            attributes: [.font: font, .link: url, .replyChip: ReplyChip(fill: fill, symbol: symbol, image: image, card: card)],
        )
        if symbol != nil || image != nil { chip.addAttribute(.kern, value: ReplyStyle.chipIconRoom, range: NSRange(location: 0, length: 1)) }
        return chip
    }

    private static func suffix(_ text: String, font: NSFont, colour: NSColor) -> NSAttributedString {
        NSAttributedString(string: " · \(text)", attributes: [.font: font, .foregroundColor: colour])
    }
}
