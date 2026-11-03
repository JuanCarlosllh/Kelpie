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
        ("rust", "fn main() {\n    let s = \"hi\"; // c\n    println!(\"{}\", s);\n}\n"),
        ("java", "class A {\n    int f() { return 1; } // c\n    String s = \"hi\";\n}\n"),
        ("sql", "SELECT id, name FROM users WHERE name = 'x'; -- c\n"),
        ("hcl", "service \"web\" {\n  port = 8080 # c\n  tags = [\"a\"]\n}\n"),
        ("terraform", "resource \"aws_s3_bucket\" \"b\" {\n  bucket = var.name # c\n  count  = length(local.items)\n}\n"),
        ("toml", "[package]\nname = \"kelpie\" # c\nversion = 1\n"),
        ("dockerfile", "FROM alpine:3.20\n# c\nRUN echo \"hi\"\nENV A=1\n"),
        ("make", "CC = cc\n# c\nall: main.o\n\t$(CC) -o app main.o\n"),
        ("gomod", "module example.com/app\n\ngo 1.22\n\nrequire github.com/x/y v1.2.3 // indirect\n"),
        ("gosum", "github.com/x/y v1.2.3 h1:abcdefghijklmnopqrstuvwxyz0123456789ABCDEFG=\n"),
        ("html", "<!-- c -->\n<div class=\"a\">Hi</div>\n"),
        ("xml", "<?xml version=\"1.0\"?>\n<!-- c -->\n<a b=\"x\">t</a>\n"),
        ("css", "/* c */\n.a { color: red; }\n"),
        ("scss", "// c\n$x: 1px;\n.a { width: $x; }\n"),
        ("proto", "syntax = \"proto3\";\n// c\nmessage A { string b = 1; }\n"),
        ("graphql", "# c\nquery Q { user(id: 1) { name } }\n"),
        ("csharp", "using System;\n// c\nclass A { string s = \"x\"; }\n"),
        ("gotmpl", "{{/* c */}}\n{{ define \"app\" }}{{ .Values.name }}{{ end }}\n"),
    ]

    @Test(arguments: [
        ("Main.swift", "swift"), ("app.js", "javascript"), ("app.jsx", "javascript"), ("app.mjs", "javascript"),
        ("app.ts", "typescript"), ("app.tsx", "tsx"), ("main.go", "go"), ("tool.py", "python"), ("package.json", "json"),
        ("run.sh", "bash"), ("run.zsh", "bash"), ("ci.yml", "yaml"), ("ci.yaml", "yaml"), ("README.md", "markdown"), ("NOTES.MD", "markdown"),
        ("lib.rs", "rust"), ("Main.java", "java"), ("schema.sql", "sql"), ("QUERY.SQL", "sql"),
        ("user.avsc", "json"), ("events.jsonl", "json"), (".prettierrc", "json"), (".eslintrc", "json"),
        ("main.tf", "terraform"), ("prod.tfvars", "terraform"), ("config.hcl", "hcl"), ("Cargo.toml", "toml"), ("Cargo.lock", "toml"),
        ("Dockerfile", "dockerfile"), ("Dockerfile.dev", "dockerfile"), ("api.dockerfile", "dockerfile"), ("Containerfile", "dockerfile"),
        ("Makefile", "make"), ("makefile", "make"), ("GNUmakefile", "make"), ("rules.mk", "make"), ("go.mod", "gomod"), ("go.sum", "gosum"),
        ("index.html", "html"), ("page.htm", "html"), ("pom.xml", "xml"), ("App.csproj", "xml"), ("Directory.Build.props", "xml"),
        ("icon.svg", "xml"), ("Info.plist", "xml"), ("site.css", "css"), ("site.scss", "scss"), ("api.proto", "proto"),
        ("schema.graphql", "graphql"), ("schema.graphqls", "graphql"), ("query.gql", "graphql"),
        ("Program.cs", "csharp"), ("_helpers.tpl", "gotmpl"), ("chart.gotmpl", "gotmpl"),
        ("cloudwatch.json.tpl", "json"), ("values.yaml.tmpl", "yaml"), ("config.json.example", "json"), ("main.tf.template", "terraform"),
    ])
    func anExtensionPicksItsGrammar(path: String, id: String) {
        #expect(Grammar(path: "/work/\(path)")?.id == id)
    }

    @Test(arguments: ["/work/notes.txt", "/work/archive.tar.gz", "/work/.env", "/work/user-data.tftpl", "/work/.env.example"])
    func otherFilesHaveNoGrammar(path: String) {
        #expect(Grammar(path: path) == nil)
    }

    /// Git hooks and many scripts have no extension, and only their first line says what they are.
    @Test(arguments: [
        ("#!/bin/bash\nset -e\n", "bash"),
        ("#!/usr/bin/env bash\n", "bash"),
        ("#!/bin/sh -e\n", "bash"),
        ("#!/usr/bin/zsh\n", "bash"),
        ("#!/usr/bin/env -S python3 -u\n", "python"),
        ("#!/usr/bin/python3\n", "python"),
        ("#!/usr/bin/env node\n", "javascript"),
        ("#!/usr/bin/env bash\r\nset -e\r\n", "bash"),
    ])
    func aShebangPicksTheGrammarOfAFileWithoutExtension(text: String, id: String) {
        #expect(Grammar.id(forPath: "/repo/.git/hooks/pre-commit", text: text) == id)
    }

    @Test(arguments: ["echo hi\n", "#!/usr/bin/env ruby\n", "#!\n", ""])
    func anUnknownOrMissingShebangPicksNothing(text: String) {
        #expect(Grammar.id(forPath: "/work/deploy", text: text) == nil)
    }

    @Test func anExtensionWinsOverAShebang() {
        #expect(Grammar.id(forPath: "/work/tool.py", text: "#!/bin/bash\n") == "python")
    }

    /// A markdown fence names its language by grammar, extension, interpreter or a common alias, in any case.
    @Test(arguments: [
        ("swift", "swift"), ("Swift", "swift"), ("ts", "typescript"), ("js {1,3}", "javascript"), ("sh", "bash"),
        ("shell", "bash"), ("console", "bash"), ("yml", "yaml"), ("golang", "go"), ("python3", "python"), ("tf", "terraform"),
        ("mermaid", nil), ("", nil),
    ] as [(String, String?)])
    func aFenceNamesItsGrammar(info: String, id: String?) {
        #expect(Grammar.id(forFence: info) == id)
    }

    /// The Swift highlight query takes about 0.3 s to compile, which every opened file would otherwise pay on the main thread.
    @Test func aLanguageCompilesItsQueryOnce() throws {
        let first = try #require(Grammar(id: "swift")?.configuration.queries[.highlights])
        let second = try #require(Grammar(path: "/work/Other.swift")?.configuration.queries[.highlights])

        #expect(first === second)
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
