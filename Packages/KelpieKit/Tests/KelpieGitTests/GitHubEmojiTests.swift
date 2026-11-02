import KelpieCore
@testable import KelpieGit
import Testing

struct GitHubEmojiTests {
    private static let base = "https://github.githubassets.com/images/icons/emoji"

    /// GitHub names each image by its code points without joiners or variation selectors, so Kelpie puts them back.
    @Test(arguments: [
        ("unicode/1f44b.png?v8", "👋"),
        ("unicode/1f1fa-1f1f8.png?v8", "🇺🇸"),
        ("unicode/2197.png?v8", "↗️"),
        ("unicode/1f468-1f469-1f467-1f466.png?v8", "👨‍👩‍👧‍👦"),
        ("unicode/0023-20e3.png?v8", "#️⃣"),
        ("octocat.png?v8", nil),
        ("unicode/zzz.png?v8", nil),
    ] as [(String, String?)])
    func anImageNameGivesItsCharacter(path: String, character: String?) {
        let found = GitHubEmoji.character(fromImage: "\(Self.base)/\(path)")

        #expect(found == character)
        if let found { #expect(found.count == 1) }
    }

    @Test func shortcodesAreFoundInText() {
        let names = GitHubEmoji.shortcodes(in: "Hi :wave: :+1: and :t-rex:, not : spaced :")

        #expect(names.isSuperset(of: ["wave", "+1", "t-rex"]))
        #expect(!names.contains(" spaced "))
    }

    @Test func theTableKeepsOnlyEmojiWithCharacters() throws {
        let output = #"{"wave":"\#(Self.base)/unicode/1f44b.png?v8","octocat":"\#(Self.base)/octocat.png?v8"}"#

        #expect(try GitHubEmoji.table(output) == ["wave": "👋"])
    }

    @Test func aTableThatIsNotAMapFails() {
        #expect(throws: PullRequestError.failed) { try GitHubEmoji.table("[]") }
    }
}
