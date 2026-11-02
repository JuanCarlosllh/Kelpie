import Foundation

struct TextEdit: Sendable {
    let range: NSRange
    let inserted: String
}

/// Loads the grammar, parses and queries off the main thread, so a keystroke never waits for tree-sitter.
actor HighlightWorker {
    private let grammar: String
    private var highlighter: Highlighter?

    init(grammar: String) {
        self.grammar = grammar
    }

    /// `edits` are those since the previous call, in order, and `text` is the text after them. The first call parses `text` whole.
    func update(_ edits: [TextEdit], text: String, colouring range: NSRange) -> [Highlight] {
        guard let highlighter else {
            guard let loaded = Grammar(id: grammar) else { return [] }
            let created = Highlighter(grammar: loaded, text: text)
            highlighter = created
            return created.highlights(in: range)
        }
        if !edits.isEmpty {
            for edit in edits {
                highlighter.edit(replacing: edit.range, with: edit.inserted)
            }
            highlighter.parse(text)
        }
        return highlighter.highlights(in: range)
    }
}
