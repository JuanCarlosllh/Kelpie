@testable import KelpieEditor
import SwiftTreeSitter
import Testing

/// A grammar that loads but whose query fails or whose parser rejects ordinary code would leave a file uncoloured with no error.
struct GrammarTests {
    static let samples: [(id: String, source: String)] = [
        ("swift", "let greeting = \"hi\" // say hi\nfunc f() -> Int { 1 }\n"),
        ("javascript", "const a = <div className=\"x\">{1}</div>; // c\n"),
        ("typescript", "interface A { b: number }\nconst c: A = { b: 1 }; // c\n"),
        ("tsx", "const a: number = 1;\nconst e = <b>{a}</b>;\n"),
        ("go", "package main\n\nfunc main() {\n\tx := \"s\" // c\n\t_ = x\n}\n"),
        ("python", "def f(x):\n    return \"s\"  # c\n"),
        ("json", "{\"a\": [1, true, null]}\n"),
        ("bash", "echo \"hi\" # c\nif [ -f x ]; then ls; fi\n"),
        ("yaml", "a: 1\nb: [x, \"y\"] # c\n"),
        ("markdown", "# Title\n\n- item\n\n```swift\nlet a = 1\n```\n"),
    ]

    @Test(arguments: [
        ("Main.swift", "swift"), ("app.js", "javascript"), ("app.jsx", "javascript"), ("app.mjs", "javascript"),
        ("app.ts", "typescript"), ("app.tsx", "tsx"), ("main.go", "go"), ("tool.py", "python"), ("package.json", "json"),
        ("run.sh", "bash"), ("run.zsh", "bash"), ("ci.yml", "yaml"), ("ci.yaml", "yaml"), ("README.md", "markdown"), ("NOTES.MD", "markdown"),
    ])
    func anExtensionPicksItsGrammar(path: String, id: String) {
        #expect(Grammar(path: "/work/\(path)")?.id == id)
    }

    @Test(arguments: ["/work/notes.txt", "/work/Makefile", "/work/archive.tar.gz"])
    func otherFilesHaveNoGrammar(path: String) {
        #expect(Grammar(path: path) == nil)
    }

    @Test(arguments: samples)
    func eachGrammarParsesItsSampleAndHighlightsIt(id: String, source: String) throws {
        let grammar = try #require(Grammar(id: id))
        let parser = Parser()
        try parser.setLanguage(grammar.configuration.language)
        let tree = try #require(parser.parse(source))

        #expect(tree.rootNode?.hasError == false)
        let query = try #require(grammar.configuration.queries[.highlights])
        let highlights = query.execute(in: tree).resolve(with: .init(string: source)).highlights()
        #expect(!highlights.isEmpty)
    }
}
