import Foundation
import KelpieCore
import SwiftTreeSitter
import Synchronization
import TreeSitterBash
import TreeSitterCSharp
import TreeSitterCSS
import TreeSitterDockerfile
import TreeSitterGo
import TreeSitterGoMod
import TreeSitterGosum
import TreeSitterGoTemplate
import TreeSitterGraphQL
import TreeSitterHCL
import TreeSitterHTML
import TreeSitterJava
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterMake
import TreeSitterMarkdown
import TreeSitterProto
import TreeSitterPython
import TreeSitterRust
import TreeSitterSCSS
import TreeSitterSQL
import TreeSitterSwift
import TreeSitterTOML
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterXML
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
    /// The exact file name first, then the extension, then a shebang on the first line of `text`.
    static func id(forPath path: String, text: String = "") -> String? {
        let url = URL(filePath: path)
        let name = url.lastPathComponent
        let named = names[name] ?? (name.hasPrefix("Dockerfile.") ? "dockerfile" : nil)
        let outer = url.pathExtension.lowercased()
        let wrapped = wrappers.contains(outer) ? extensions[url.deletingPathExtension().pathExtension.lowercased()] : nil
        return named ?? wrapped ?? extensions[outer] ?? shebang(text)
    }

    /// A markdown fence names its language as `swift`, `js {1,3}` or `Shell`: a grammar, an extension, an interpreter or an alias.
    static func id(forFence info: String) -> String? {
        guard let word = info.split(whereSeparator: { $0.isWhitespace || $0 == "{" }).first?.lowercased() else { return nil }
        if languages[word] != nil { return word }
        return fenceAliases[word] ?? extensions[word] ?? interpreters[word]
    }

    private static let fenceAliases = ["shell": "bash", "console": "bash", "shellsession": "bash", "golang": "go", "docker": "dockerfile", "jsonc": "json"]

    /// `#!/usr/bin/env -S python3 -u` names python3: the program, or the first word after `env` and its options.
    private static func shebang(_ text: String) -> String? {
        guard text.hasPrefix("#!") else { return nil }
        let words = text.dropFirst(2).prefix { !$0.isNewline }.split(whereSeparator: \.isWhitespace)
        guard let program = words.first?.split(separator: "/").last else { return nil }
        let name = program == "env" ? words.dropFirst().first { !$0.hasPrefix("-") } : program
        return name.flatMap { interpreters[String($0)] }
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
        "hcl": { tree_sitter_hcl() },
        "terraform": { tree_sitter_hcl() },
        "toml": { tree_sitter_toml() },
        "dockerfile": { tree_sitter_dockerfile() },
        "make": { tree_sitter_make() },
        "gomod": { tree_sitter_gomod() },
        "gosum": { tree_sitter_gosum() },
        "html": { tree_sitter_html() },
        "xml": { tree_sitter_xml() },
        "css": { tree_sitter_css() },
        "scss": { tree_sitter_scss() },
        "proto": { tree_sitter_proto() },
        "graphql": { tree_sitter_graphql() },
        "csharp": { tree_sitter_c_sharp() },
        "gotmpl": { tree_sitter_gotmpl() },
    ]

    private static let names: [String: String] = [
        ".prettierrc": "json", ".eslintrc": "json",
        "Cargo.lock": "toml",
        "Dockerfile": "dockerfile", "Containerfile": "dockerfile",
        "Makefile": "make", "makefile": "make", "GNUmakefile": "make",
        "go.mod": "gomod", "go.sum": "gosum",
    ]
    private static let interpreters: [String: String] = [
        "sh": "bash", "bash": "bash", "zsh": "bash", "dash": "bash", "ksh": "bash",
        "python": "python", "python3": "python",
        "node": "javascript",
    ]
    private static let extensions: [String: String] = [
        "swift": "swift",
        "js": "javascript", "jsx": "javascript", "mjs": "javascript", "cjs": "javascript",
        "ts": "typescript", "mts": "typescript", "cts": "typescript",
        "tsx": "tsx",
        "go": "go",
        "py": "python",
        "json": "json", "avsc": "json", "jsonl": "json",
        "sh": "bash", "bash": "bash", "zsh": "bash",
        "yml": "yaml", "yaml": "yaml",
        "md": "markdown", "markdown": "markdown",
        "rs": "rust",
        "java": "java",
        "sql": "sql",
        "hcl": "hcl",
        "tf": "terraform", "tfvars": "terraform",
        "toml": "toml",
        "dockerfile": "dockerfile",
        "mk": "make",
        "html": "html", "htm": "html",
        "xml": "xml", "csproj": "xml", "props": "xml", "targets": "xml", "xsd": "xml", "svg": "xml", "plist": "xml",
        "css": "css",
        "scss": "scss",
        "proto": "proto",
        "graphql": "graphql", "graphqls": "graphql", "gql": "graphql",
        "cs": "csharp",
        "tpl": "gotmpl", "gotmpl": "gotmpl",
    ]
    /// `cloudwatch.json.tpl` is JSON with placeholders, so a known extension before one of these wins.
    private static let wrappers: Set<String> = ["tpl", "tmpl", "template", "example", "sample", "dist"]
}
