import Foundation

/// The colours of a markdown fence's code, for the views outside the editor that show code, such as a conversation's replies.
public enum FenceHighlights {
    /// Nil when the fence names no language with a grammar, or when the code is too long, or has a line too long, to colour quickly.
    public static func of(_ source: String, fence info: String) -> [Highlight]? {
        let length = (source as NSString).length
        guard length <= EditorView.highlightLimit, let id = Grammar.id(forFence: info), let grammar = Grammar(id: id),
              !source.split(separator: "\n").contains(where: { $0.utf16.count > EditorView.longLine })
        else { return nil }
        return Highlighter(grammar: grammar, text: source).highlights(in: NSRange(location: 0, length: length))
    }
}
