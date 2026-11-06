import Foundation

extension Renderer {
    private enum Piece {
        case text(String, style: Style)
        case raw(String)
    }

    private struct Style: Equatable {
        var strong = false
        var emphasis = false
        var strike = false
        var code = false
        var link: String?

        init(_ marks: [AtlassianMark]) {
            for mark in marks {
                switch mark.type {
                case "strong": strong = true
                case "em": emphasis = true
                case "strike": strike = true
                case "code": code = true
                case "link": link = mark.href
                default: break
                }
            }
        }
    }

    func paragraph(_ nodes: [AtlassianNode]) -> String {
        var text = inline(nodes, breaks: true)
        while text.hasSuffix("\\\n") { text.removeLast(2) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Runs with the same marks join first, so `**a****b**` never appears.
    func inline(_ nodes: [AtlassianNode], breaks: Bool) -> String {
        var pieces: [Piece] = []
        for node in nodes {
            let piece = piece(of: node, breaks: breaks)
            if case let .text(text, style) = piece, case let .text(previous, previousStyle)? = pieces.last, style == previousStyle {
                pieces[pieces.count - 1] = .text(previous + text, style: style)
            } else {
                pieces.append(piece)
            }
        }
        return pieces.map { piece in
            switch piece {
            case let .raw(text): text
            case let .text(text, style): styled(text, style, breaks: breaks)
            }
        }.joined()
    }

    private func piece(of node: AtlassianNode, breaks: Bool) -> Piece {
        switch node.type {
        case "text": return .text(node.text ?? "", style: Style(node.marks))
        case "hardBreak": return .raw(breaks ? "\\\n" : " ")
        case "mention": return .raw(escape(node.attrs.text ?? "@someone"))
        case "emoji": return .raw(escape(node.attrs.text ?? node.attrs.shortName ?? ""))
        case "date": return .raw(escape(date(node.attrs.timestamp) ?? ""))
        case "status": return .raw(codeSpan((node.attrs.text ?? "").uppercased()))
        case "mediaInline": return .raw(attachment(node))
        case "inlineCard":
            guard let url = node.attrs.url else { return .raw("") }
            return .raw(link(text: escape(Self.cardTitle(url)), url: url))
        default: return .raw(escape(plainText(node)))
        }
    }

    private func styled(_ text: String, _ style: Style, breaks: Bool) -> String {
        var body: String
        if style.code {
            body = codeSpan(text)
        } else {
            let core = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !core.isEmpty else { return breaks ? escape(text) : " " }
            let lead = escape(String(text.prefix(while: \.isWhitespace)), breaks: breaks)
            let trail = escape(String(text.reversed().prefix(while: \.isWhitespace).reversed()), breaks: breaks)
            // DEFERRED (2026-11-06) — CommonMark refuses ** between punctuation and a letter, such as "**Done.**next"; Jira rarely splits marks there.
            body = escape(core, breaks: breaks)
            if style.strike { body = "~~\(body)~~" }
            if style.emphasis { body = "*\(body)*" }
            if style.strong { body = "**\(body)**" }
            body = lead + body + trail
        }
        if let href = style.link { body = link(text: body, url: href) }
        return body
    }

    func link(text: String, url: String) -> String {
        let destination = url.replacing("<", with: "%3C").replacing(">", with: "%3E").replacing(" ", with: "%20").replacing("\\", with: "%5C").replacing(
            "\n",
            with: "",
        )
        return "[\(text)](<\(destination)>)"
    }

    func codeSpan(_ text: String) -> String {
        let flat = text.replacing("\r\n", with: " ").replacing("\r", with: " ").replacing("\n", with: " ")
        let ticks = String(repeating: "`", count: Self.longestRun(of: "`", in: flat) + 1)
        let pad = flat.hasPrefix("`") || flat.hasSuffix("`") ? " " : ""
        return "\(ticks)\(pad)\(flat)\(pad)\(ticks)"
    }

    /// Every ASCII punctuation character may be escaped in CommonMark, so none can start markup.
    func escape(_ text: String, breaks: Bool = true) -> String {
        var result = ""
        for character in text {
            if character == "\n" || character == "\r\n" || character == "\r" {
                result += breaks ? "\\\n" : " "
            } else if character.isASCII, character.isPunctuation || character.isSymbol {
                result += "\\" + String(character)
            } else {
                result.append(character)
            }
        }
        return result
    }

    private func date(_ timestamp: String?) -> String? {
        guard let milliseconds = timestamp.flatMap(Double.init) else { return nil }
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale)
        style.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return Date(timeIntervalSince1970: milliseconds / 1000).formatted(style)
    }

    /// A Jira issue link reads as its key, as Jira shows a smart link.
    private static func cardTitle(_ url: String) -> String {
        guard let parsed = URL(string: url), let index = parsed.pathComponents.firstIndex(of: "browse"),
              parsed.pathComponents.indices.contains(index + 1)
        else { return url }
        return parsed.pathComponents[index + 1]
    }
}
