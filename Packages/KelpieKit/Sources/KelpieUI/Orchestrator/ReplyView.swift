import AppKit
import KelpieCore
import SwiftUI

/// An orchestrator reply, block by block, with the workers, pull requests and links it names drawn as chips inside its text.
struct ReplyView: View {
    let text: String
    let model: WorkspaceModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let attention = StatusTint.orange.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
        let inline = ReplyInline(model: model, attention: attention)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(MarkdownBlocks.parse(text).enumerated()), id: \.offset) { _, block in
                ReplyBlockView(block: block, inline: inline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tint(Color.orchestrator)
        .environment(\.openURL, OpenURLAction { url in
            guard let terminal = ReplyInline.worker(in: url) else { return .systemAction }
            model.previewWorker(terminal)
            return .handled
        })
    }
}

private struct ReplyBlockView: View {
    let block: MarkdownBlock
    let inline: ReplyInline

    var body: some View {
        switch block {
        case let .paragraph(text):
            line(text)
        case let .heading(level, text):
            line(text).font(level == 1 ? .title3.weight(.semibold) : level == 2 ? .headline : .subheadline.weight(.semibold))
        case let .list(items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(item.marker).foregroundStyle(.secondary).monospacedDigit().frame(minWidth: 14, alignment: .trailing)
                        line(item.text)
                    }
                    .padding(.leading, Double(item.depth) * 18)
                }
            }
        case let .code(language, code):
            CodeBlockView(language: language, code: code)
        case let .quote(text):
            HStack(spacing: 10) {
                Color.orchestrator.opacity(0.5).frame(width: 3)
                line(text).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case let .table(header, rows):
            TableBlockView(header: header, rows: rows, inline: inline)
        case .rule:
            Divider().padding(.vertical, 2)
        }
    }

    private func line(_ text: String) -> some View {
        Text(inline.attributed(text))
            .textSelection(.enabled)
            .lineSpacing(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Monospaced, scrolled sideways rather than wrapped, with its language and a copy button.
private struct CodeBlockView: View {
    let language: String?
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language ?? "code").font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .controlSize(.small)
                .help("Copy the code")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            Divider()
            ScrollView(.horizontal) {
                Text(code).font(.callout.monospaced()).textSelection(.enabled).fixedSize().padding(10)
            }
        }
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.map { "\($0) code" } ?? "Code")
    }
}

private struct TableBlockView: View {
    let header: [String]
    let rows: [[String]]
    let inline: ReplyInline

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    ForEach(Array(header.enumerated()), id: \.offset) { _, cell in Text(inline.attributed(cell, labelled: false)).fontWeight(.semibold) }
                }
                Divider().gridCellUnsizedAxes(.horizontal)
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in Text(inline.attributed(cell, labelled: false)).textSelection(.enabled) }
                    }
                }
            }
            .padding(10)
        }
        .background(Color.primary.opacity(0.03), in: .rect(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
    }
}

/// Inline markdown, then the spans `ReplyLinks` finds restyled as chips. Code spans keep their text.
@MainActor
struct ReplyInline {
    private nonisolated static let workerScheme = "kelpie-worker"

    let model: WorkspaceModel
    var attention: Color = .orange

    nonisolated static func worker(in url: URL) -> TerminalID? {
        guard url.scheme == workerScheme, let number = url.host.flatMap(Int.init) else { return nil }
        return TerminalID(rawValue: number)
    }

    /// Only the first mention of a worker says its status, and `labelled` false, as in a table, says none.
    func attributed(_ text: String, labelled: Bool = true) -> AttributedString {
        var attributed = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
        for run in attributed.runs where run.inlinePresentationIntent?.contains(.code) == true {
            attributed[run.range].backgroundColor = Color.primary.opacity(0.08)
        }
        let plain = String(attributed.characters)
        let links = ReplyLinks.scan(plain, names: names)
        var mentioned: Set<TerminalID> = []
        let firsts = links.map { link in
            guard labelled, case let .worker(terminal) = link.kind else { return false }
            return mentioned.insert(terminal).inserted
        }
        for (link, first) in zip(links, firsts).reversed() {
            let range = Self.range(link.range, of: plain, in: attributed)
            guard !attributed[range].runs.contains(where: { $0.inlinePresentationIntent?.contains(.code) == true }) else { continue }
            attributed.replaceSubrange(range, with: chip(link.kind, text: String(plain[link.range]), labelled: first))
        }
        return attributed
    }

    private var names: [(String, TerminalID)] {
        model.workerRows.flatMap { row in
            let key = model.jiraIssue(of: .worktree(row.worker.worktree))?.issue.key.rawValue
            return [key, row.worker.branch, "terminal \(row.id.rawValue)"].compactMap { $0.map { ($0, row.id) } }
        }
    }

    private func chip(_ kind: ReplyLink.Kind, text: String, labelled: Bool) -> AttributedString {
        switch kind {
        case let .worker(terminal): worker(terminal, text: text, labelled: labelled)
        case let .pullRequest(url, number): pullRequest(url, number: number)
        case let .web(url): link(url, title: Self.title(of: url), tint: Color.primary.opacity(0.07))
        }
    }

    private func worker(_ terminal: TerminalID, text: String, labelled: Bool) -> AttributedString {
        guard let row = model.workerRows.first(where: { $0.id == terminal }), let url = URL(string: "\(Self.workerScheme)://\(terminal.rawValue)") else {
            return AttributedString(text)
        }
        let needsYou = row.group == .needsYou
        var chip = link(url, title: text, tint: (needsYou ? Color.orange : Color.orchestrator).opacity(0.16))
        chip.inlinePresentationIntent = .stronglyEmphasized
        let jira = model.jiraIssue(of: .worktree(row.worker.worktree))
        if !labelled {
            return chip
        } else if needsYou {
            chip += Self.suffix("needs you", colour: attention)
        } else if let jira, text.caseInsensitiveCompare(jira.issue.key.rawValue) == .orderedSame {
            chip += Self.suffix(jira.issue.status, colour: .secondary)
        }
        return chip
    }

    private func pullRequest(_ url: URL, number: Int) -> AttributedString {
        let known = model.workerRows.lazy.compactMap { model.pullRequest(of: .worktree($0.worker.worktree)) }
            .first { $0.number == number && $0.url.path.trimmingCharacters(in: ["/"]) == url.path.trimmingCharacters(in: ["/"]) }
        var chip = link(url, title: "#\(number)", tint: Color.orchestrator.opacity(0.12))
        chip.inlinePresentationIntent = .stronglyEmphasized
        if let known { chip += Self.suffix(known.status.label, colour: .secondary) }
        return chip
    }

    private func link(_ url: URL, title: String, tint: Color) -> AttributedString {
        var chip = AttributedString("\u{2009}\(title)\u{2009}")
        chip.link = url
        chip.backgroundColor = tint
        return chip
    }

    private static func suffix(_ text: String, colour: Color) -> AttributedString {
        var suffix = AttributedString(" · \(text)")
        suffix.foregroundColor = colour
        return suffix
    }

    /// A link reads as its host and path, such as "127.0.0.1:14319" or "linear.app/acme/…".
    private static func title(of url: URL) -> String {
        let host = [url.host, url.port.map { ":\($0)" }].compactMap(\.self).joined()
        let path = url.path == "/" ? "" : url.path
        let title = host + path
        return title.count > 42 ? title.prefix(41) + "…" : title
    }

    private static func range(_ range: Range<String.Index>, of plain: String, in attributed: AttributedString) -> Range<AttributedString.Index> {
        let lower = attributed.characters.index(attributed.startIndex, offsetBy: plain.distance(from: plain.startIndex, to: range.lowerBound))
        let upper = attributed.characters.index(lower, offsetBy: plain.distance(from: range.lowerBound, to: range.upperBound))
        return lower ..< upper
    }
}
