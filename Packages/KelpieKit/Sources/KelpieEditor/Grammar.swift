import Foundation
import KelpieCore
import SwiftTreeSitter
import TreeSitterBash
import TreeSitterGo
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterMarkdown
import TreeSitterPython
import TreeSitterSwift
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterYAML

/// A tree-sitter language with the highlight query that Kelpie bundles for it.
public struct Grammar: Sendable {
    public let id: String
    let configuration: LanguageConfiguration

    public init?(path: String) {
        guard let id = Self.extensions[URL(filePath: path).pathExtension.lowercased()] else { return nil }
        self.init(id: id)
    }

    init?(id: String) {
        guard let language = Self.languages[id],
              let queries = Bundle.module.url(forResource: id, withExtension: nil, subdirectory: "queries")
        else { return nil }
        do {
            configuration = try LanguageConfiguration(language(), name: id, queriesURL: queries)
        } catch {
            Log.editor.error("grammar \(id, privacy: .public) has a broken query: \(String(describing: error), privacy: .public)")
            return nil
        }
        self.id = id
    }

    private static let languages: [String: @Sendable () -> OpaquePointer] = [
        "swift": { tree_sitter_swift() },
        "javascript": { tree_sitter_javascript() },
        "typescript": { tree_sitter_typescript() },
        "tsx": { tree_sitter_tsx() },
        "go": { tree_sitter_go() },
        "python": { tree_sitter_python() },
        "json": { tree_sitter_json() },
        "bash": { tree_sitter_bash() },
        "yaml": { tree_sitter_yaml() },
        "markdown": { tree_sitter_markdown() },
    ]

    private static let extensions: [String: String] = [
        "swift": "swift",
        "js": "javascript", "jsx": "javascript", "mjs": "javascript", "cjs": "javascript",
        "ts": "typescript", "mts": "typescript", "cts": "typescript",
        "tsx": "tsx",
        "go": "go",
        "py": "python",
        "json": "json",
        "sh": "bash", "bash": "bash", "zsh": "bash",
        "yml": "yaml", "yaml": "yaml",
        "md": "markdown", "markdown": "markdown",
    ]
}
