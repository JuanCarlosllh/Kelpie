import Foundation
import KelpieCore
@testable import KelpieThemes
import Testing

struct ThemeSourceTests {
    @Test(arguments: [
        ("https://github.com/rose-pine/vscode", "https://raw.githubusercontent.com/rose-pine/vscode/HEAD/package.json"),
        ("https://github.com/rose-pine/vscode.git", "https://raw.githubusercontent.com/rose-pine/vscode/HEAD/package.json"),
        (" https://www.github.com/rose-pine/vscode/ ", "https://raw.githubusercontent.com/rose-pine/vscode/HEAD/package.json"),
        (
            "https://github.com/catppuccin/vscode/tree/main/packages/catppuccin-vsc",
            "https://raw.githubusercontent.com/catppuccin/vscode/main/packages/catppuccin-vsc/package.json",
        ),
    ])
    func aRepositoryURLPointsAtItsManifestOnGitHubsRawHost(given: String, manifest: String) throws {
        #expect(try ThemeSource.parse(given).raw("package.json").absoluteString == manifest)
    }

    @Test(arguments: [
        "http://github.com/rose-pine/vscode", "https://gitlab.com/rose-pine/vscode", "https://github.com/rose-pine",
        "https://github.com/rose-pine/vscode/blob/main/package.json", "https://github.com/a/b/tree/main/../../x", "rose-pine/vscode",
        "https://github.com.evil.example/a/b", "https://github.com/a b/c",
    ])
    func anythingElseFailsWithTheUsageBeforeAnyRequest(given: String) {
        #expect(throws: CommandError.invalidArguments(ThemeSource.usage)) { try ThemeSource.parse(given) }
    }

    @Test func theSourceKeepsACanonicalURL() throws {
        #expect(try ThemeSource.parse("https://github.com/rose-pine/vscode.git").url == "https://github.com/rose-pine/vscode")
        #expect(try ThemeSource.parse("https://github.com/c/v/tree/main/p/q").url == "https://github.com/c/v/tree/main/p/q")
    }

    @Test func aManifestGivesTheExtensionAndItsThemesWithLocalisedLabels() throws {
        let manifest = try ThemeManifest.parse(Data(#"""
        {"name": "theme-solarized-dark", "displayName": "%displayName%", "publisher": "vscode",
         "contributes": {"themes": [{"id": "Solarized Dark", "label": "%themeLabel%", "uiTheme": "vs-dark",
                                     "path": "./themes/solarized-dark-color-theme.json"}]}}
        """#.utf8), in: "x", publisher: "microsoft", name: "vscode")
        let labelled = manifest.labelled(by: Data(#"{"displayName": "Solarized Dark Theme", "themeLabel": {"message": "Solarized Dark"}}"#.utf8))

        #expect(manifest.isLocalised)
        #expect(labelled.extensionID == "vscode.theme-solarized-dark")
        #expect(labelled.title == "Solarized Dark Theme")
        #expect(labelled.themes == [ThemeDownload.Theme(label: "Solarized Dark", uiTheme: "vs-dark", path: "./themes/solarized-dark-color-theme.json")])
    }

    @Test func aManifestWithoutThemesOrJSONSaysSo() {
        #expect(throws: CommandError.invalidArguments("the extension at x lists no colour themes")) {
            try ThemeManifest.parse(Data(#"{"name": "a", "contributes": {"languages": []}}"#.utf8), in: "x", publisher: "p", name: "n")
        }
        #expect(throws: CommandError.invalidArguments("the package.json at x is not JSON")) {
            try ThemeManifest.parse(Data("<html>".utf8), in: "x", publisher: "p", name: "n")
        }
    }

    @Test(arguments: [
        "https://raw.githubusercontent.com/a/b/HEAD/x", "https://open-vsx.org/api/a/b/latest", "https://openvsx.eclipsecontent.org/a/b.vsix",
    ])
    func onlyTheThreeHostsAreAsked(url: String) throws {
        #expect(try ThemeTransport.allows(#require(URL(string: url))))
    }

    @Test(arguments: ["http://raw.githubusercontent.com/a", "https://github.com/a/b", "https://evil.example/x", "https://open-vsx.org.evil.example/x"])
    func anyOtherHostOrSchemeIsRefused(url: String) throws {
        #expect(try !ThemeTransport.allows(#require(URL(string: url))))
    }
}

private func atkManifest(publisher: String = "pub", name: String = "ext", _ themes: [(String, String)]) -> Data {
    let list = themes.map { ["label": $0.0, "path": $0.1, "uiTheme": "vs-dark"] }
    let object: [String: Any] = ["publisher": publisher, "name": name, "contributes": ["themes": list]]
    return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

@Suite("Attacks on theme sources") struct ThemeSourceAttackTests {
    @Test("Catches: a manifest with junk entries or other JSON types in its fields crashes the import")
    func manifestJunkIsSkipped() throws {
        let text = """
        {"publisher": 5, "name": ["x"], "displayName": {"a": 1},
         "contributes": {"themes": [null, "x", 7, {"path": 5}, {"label": 3, "path": "t.json"}, {"id": "named", "path": "u.json"}]}}
        """
        let manifest = try ThemeManifest.parse(Data(text.utf8), in: "here", publisher: "owner", name: "repo")
        #expect(manifest.extensionID == "owner.repo")
        #expect(manifest.themes.map(\.path) == ["t.json", "u.json"])
        #expect(manifest.themes.map(\.label) == ["t.json", "named"])
        for text in ["[]", "null", "\"x\"", "{\"contributes\": {\"themes\": {}}}", "{\"contributes\": []}", String(repeating: "[", count: 100_000)] {
            #expect(throws: CommandError.self) { try ThemeManifest.parse(Data(text.utf8), in: "here", publisher: "o", name: "r") }
        }
    }

    @Test("Catches: a label that points at a missing nls key or a nested message is shown raw")
    func nlsLabels() throws {
        let manifest = try ThemeManifest.parse(
            atkManifest(publisher: "p", name: "n", [("%a%", "a.json"), ("%b%", "b.json"), ("%missing%", "c.json"), ("%%", "d.json"), ("%", "e.json")]),
            in: "here", publisher: "p", name: "n",
        )
        let nls = Data(#"{"a": "Alpha", "b": {"message": "Beta", "comment": "x"}}"#.utf8)
        #expect(manifest.labelled(by: nls).themes.map(\.label) == ["Alpha", "Beta", "missing", "%%", "%"])
        #expect(manifest.labelled(by: nil).themes.map(\.label) == ["a", "b", "missing", "%%", "%"])
        #expect(manifest.labelled(by: Data("garbage".utf8)).themes.map(\.label) == ["a", "b", "missing", "%%", "%"])
    }

    @Test("Catches: a URL that is not a plain GitHub repository or tree URL is accepted or reaches the raw host")
    func hostileURLs() {
        let refused = [
            "http://github.com/o/r", "https://github.com@evil.example/o/r", "https://github.com.evil.example/o/r", "https://evil.example/github.com/o/r",
            "https://github.com/o/r/tree/main/%2e%2e/x", "https://github.com/o/r/tree/main/a%2F..%2Fb", "https://github.com/o/r/tree/main/a%3Fb",
            "https://github.com/o/r/tree/a%2541", "https://github.com/o/r/blob/main/x", "https://github.com/o", "https://github.com/o/r/tree",
            "https://github.com/o/r/tree/main/ü", "https://github.com/o/r/tree/main/a b", "https://github.com/%2e%2e/r", "https://github.com/o/.git",
            "ftp://github.com/o/r", "github.com/o/r", "", "https://github.com./o/r", "https://github.com/o/r/tree/main//x//..",
            "https://github.com/o/r/tree/main/\u{202E}x", "https://github.com/o/r/pull/3", "https://github.com/o/r/issues",
        ]
        for text in refused {
            #expect((try? ThemeSource.parse(text)) == nil, "\(text) was accepted")
        }
        for text in ["https://github.com/o/r", "https://github.com/o/r.git", "https://GitHub.com/o/r/", "https://www.github.com/o/r/tree/v1.2/packages/x"] {
            #expect((try? ThemeSource.parse(text)) != nil, "\(text) was refused")
        }
    }

    @Test("Catches: a tree URL on the HEAD ref loses its folder in the recorded URL")
    func treeURLOnHEADKeepsItsFolder() throws {
        let source = try ThemeSource.parse("https://github.com/o/r/tree/HEAD/packages/x")
        #expect(source.url.hasSuffix("packages/x"))
    }

    @Test("Catches: a host that only looks like an allowed one, or a downgrade to http, is allowed")
    func transportAllowList() throws {
        for text in [
            "https://raw.githubusercontent.com.evil.example/x", "https://evil.example/raw.githubusercontent.com", "http://open-vsx.org/api",
            "https://open-vsx.org@evil.example/", "https://evil.example#@open-vsx.org/", "https://open-vsx.org./api", "file:///etc/passwd",
            "https://github.com/o/r", "https://media.githubusercontent.com/x", "https://eclipsecontent.org/x", "https://sub.open-vsx.org/x",
        ] {
            #expect(try !ThemeTransport.allows(#require(URL(string: text))), "\(text) is allowed")
        }
        for text in ["https://RAW.githubusercontent.com/x", "https://open-vsx.org/api/a", "https://openvsx.eclipsecontent.org/x.vsix"] {
            #expect(try ThemeTransport.allows(#require(URL(string: text))), "\(text) is refused")
        }
    }
}
