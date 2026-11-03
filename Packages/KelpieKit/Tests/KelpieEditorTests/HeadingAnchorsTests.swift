import KelpieEditor
import Testing

/// Links written for GitHub must land on the same heading in the reader, so anchors follow GitHub's rules.
struct HeadingAnchorsTests {
    @Test(arguments: [
        ("Hello, World!", "hello-world"),
        ("a & b", "a--b"),
        ("Añadir ítems", "añadir-ítems"),
        ("snake_case and kebab-case", "snake_case-and-kebab-case"),
        ("🚀 Launch", "-launch"),
        ("Step 3: `make test`", "step-3-make-test"),
        ("日本語の見出し", "日本語の見出し"),
    ])
    func aTitleBecomesGitHubsAnchor(title: String, anchor: String) {
        #expect(HeadingAnchors.slugs([title]) == [anchor])
    }

    @Test func repeatedTitlesAreNumberedInOrder() {
        #expect(HeadingAnchors.slugs(["Usage", "Usage", "Usage"]) == ["usage", "usage-1", "usage-2"])
    }

    @Test func aNumberedAnchorNeverClashesWithATitleThatSaysTheSame() {
        #expect(HeadingAnchors.slugs(["a", "a", "a-1"]) == ["a", "a-1", "a-1-1"])
    }
}
