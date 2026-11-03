import Foundation

/// The HTML that GitHub keeps in a comment, read only as far as Kelpie draws it: details fold, line breaks break,
/// and every other tag gives just its text. Comments, images and unknown markup never show as text.
enum CommentHTML {
    enum Token: Equatable {
        case detailsOpen(summary: String, isOpen: Bool)
        case detailsClose
        case lineBreak
        case text(String)
    }

    private enum Piece {
        case tag(name: String, isClosing: Bool, attributes: Set<String>)
        case text(String)
    }

    private static let breakingClosers: Set = ["p", "div", "li", "tr", "h1", "h2", "h3", "h4", "h5", "h6", "table", "ul", "ol", "blockquote", "pre"]

    static func tokens(in html: String) -> [Token] {
        var tokens: [Token] = []
        var buffer = ""
        func flush() {
            let text = collapsed(decoded(buffer))
            if !text.isEmpty { tokens.append(.text(text)) }
            buffer = ""
        }
        let pieces = pieces(of: html)
        var index = pieces.startIndex
        while index < pieces.endIndex {
            switch pieces[index] {
            case let .text(text):
                buffer += text
            case let .tag("details", false, attributes):
                flush()
                let (summary, next) = summary(in: pieces, after: index)
                tokens.append(.detailsOpen(summary: summary ?? "Details", isOpen: attributes.contains("open")))
                index = next
                continue
            case .tag("details", true, _):
                flush()
                tokens.append(.detailsClose)
            case let .tag(name, isClosing, _) where name == "br" || isClosing && breakingClosers.contains(name):
                flush()
                tokens.append(.lineBreak)
            case .tag:
                break
            }
            index += 1
        }
        flush()
        return tokens
    }

    /// A summary counts only when it is the first thing inside its details. Returns where reading goes on.
    private static func summary(in pieces: [Piece], after details: Int) -> (String?, Int) {
        var index = details + 1
        while index < pieces.endIndex, case let .text(text) = pieces[index], text.allSatisfy(\.isWhitespace) {
            index += 1
        }
        guard index < pieces.endIndex, case .tag("summary", false, _) = pieces[index] else { return (nil, details + 1) }
        var text = ""
        index += 1
        while index < pieces.endIndex {
            if case .tag("summary", true, _) = pieces[index] { break }
            if case let .text(part) = pieces[index] { text += part }
            index += 1
        }
        let summary = collapsed(decoded(text))
        return (summary.isEmpty ? nil : summary, index + 1)
    }

    private static func pieces(of html: String) -> [Piece] {
        var pieces: [Piece] = []
        var rest = Substring(html)
        while !rest.isEmpty {
            if rest.hasPrefix("<!--") {
                rest = rest.range(of: "-->").map { rest[$0.upperBound...] } ?? ""
            } else if rest.hasPrefix("<!") {
                rest = rest.firstIndex(of: ">").map { rest[rest.index(after: $0)...] } ?? ""
            } else if let (piece, after) = tag(at: rest) {
                pieces.append(piece)
                rest = after
            } else {
                let next = rest.dropFirst().firstIndex(of: "<") ?? rest.endIndex
                pieces.append(.text(String(rest[..<next])))
                rest = rest[next...]
            }
        }
        return pieces
    }

    /// Nil when the text at `rest` is not a whole tag, so a lone `<` stays text.
    private static func tag(at rest: Substring) -> (Piece, Substring)? {
        guard let match = rest.prefixMatch(of: /<(\/?)([A-Za-z][A-Za-z0-9-]*)((?:[^>"']|"[^"]*"|'[^']*')*)>/) else { return nil }
        let attributes = match.3.matches(of: /([A-Za-z_:][-A-Za-z0-9_:.]*)(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'>]+))?/)
            .map { $0.1.lowercased() }
        let piece = Piece.tag(name: match.2.lowercased(), isClosing: !match.1.isEmpty, attributes: Set(attributes))
        return (piece, rest[match.range.upperBound...])
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " "]

    private static func decoded(_ text: String) -> String {
        text.replacing(/&(#[0-9]+|#[xX][0-9A-Fa-f]+|[A-Za-z]+);/) { match in
            let name = match.1
            if let value = named[String(name)] { return value }
            let number = name.hasPrefix("#x") || name.hasPrefix("#X") ? UInt32(name.dropFirst(2), radix: 16) : UInt32(name.dropFirst())
            return number.flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.0)
        }
    }
}
