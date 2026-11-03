import AppKit

public struct MarkdownHeading: Equatable, Sendable {
    public let anchor: String
    public let level: Int
    public let range: NSRange
}

public struct MarkdownCode: Equatable, Sendable {
    public let language: String?
    public let range: NSRange
}

/// A document as one text, with where its headings and code blocks sit and every link it shows.
public struct MarkdownRendering {
    public let text: NSAttributedString
    public let headings: [MarkdownHeading]
    public let code: [MarkdownCode]
    public let links: Set<URL>
}

public enum MarkdownText {
    /// Parsing, image decoding and the build run here, off the main thread.
    @concurrent public static func render(_ source: String, path: String) async -> sending MarkdownRendering {
        build(source, path: path)
    }

    static func build(_ source: String, path: String) -> MarkdownRendering {
        let (yaml, body) = FrontMatter.split(source)
        var builder = MarkdownTextBuilder()
        if let yaml { builder.append(.code(language: "yaml", text: yaml), in: MarkdownContext()) }
        builder.append(CommentMarkdown.blocks(of: body, base: URL(filePath: path), links: .reader), in: MarkdownContext())
        return builder.finish()
    }
}
