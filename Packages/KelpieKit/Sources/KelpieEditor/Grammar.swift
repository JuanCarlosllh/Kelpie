import Foundation
import KelpieCore
import SwiftTreeSitter
import Synchronization
import TreeSitterBash
import TreeSitterGo
import TreeSitterJava
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterMarkdown
import TreeSitterPython
import TreeSitterRust
import TreeSitterSQL
import TreeSitterSwift
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterYAML

/// A tree-sitter language with the highlight query that Kelpie bundles for it.
public struct Grammar: Sendable {
    public let id: String
    let configuration: LanguageConfiguration

    /// These queries were written before tree-sitter let a later pattern win, so their specific patterns come first.
    var firstPatternWins: Bool {
        ["go", "json"].contains(id)
    }

    public init?(path: String) {
        guard let id = Self.id(forPath: path) else { return nil }
        self.init(id: id)
    }

    /// The grammar for a file without compiling its queries, which takes 0.3 s for Swift.
    static func id(forPath path: String) -> String? {
        extensions[URL(filePath: path).pathExtension.lowercased()]
    }

    init?(id: String) {
        guard let configuration = Self.loaded.withLock({ $0[id] }) ?? Self.load(id) else { return nil }
        self.id = id
        self.configuration = configuration
    }

    /// Queries are immutable once compiled, so every editor of a language shares one.
    private static let loaded = Mutex<[String: LanguageConfiguration]>([:])

    private static func load(_ id: String) -> LanguageConfiguration? {
        guard let language = languages[id],
              let queries = Bundle.module.url(forResource: id, withExtension: nil, subdirectory: "queries")
        else { return nil }
        do {
            let configuration = try LanguageConfiguration(language(), name: id, queriesURL: queries)
            loaded.withLock { $0[id] = configuration }
            return configuration
        } catch {
            Log.editor.error("grammar \(id, privacy: .public) has a broken query: \(String(describing: error), privacy: .public)")
            return nil
        }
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
        "rust": { tree_sitter_rust() },
        "java": { tree_sitter_java() },
        "sql": { tree_sitter_sql() },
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
        "rs": "rust",
        "java": "java",
        "sql": "sql",
    ]
}
