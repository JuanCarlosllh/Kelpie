import KelpieEditor
import Testing

/// Plans and skills open with YAML that CommonMark would draw as a rule and a heading.
struct FrontMatterTests {
    @Test func keyLinesBetweenRulesSplitOff() {
        let split = FrontMatter.split("---\nstatus: done\nupdated: 2026\n---\n# Title\n\nBody")

        #expect(split.yaml == "status: done\nupdated: 2026")
        #expect(split.body == "# Title\n\nBody")
    }

    @Test func threeDotsAlsoClose() {
        let split = FrontMatter.split("---\na: 1\n...\nText")

        #expect(split.yaml == "a: 1")
        #expect(split.body == "Text")
    }

    @Test func aByteOrderMarkAndWindowsLineEndingsStillSplit() {
        let split = FrontMatter.split("\u{FEFF}---\r\na: 1\r\n---\r\n# T\r\n")

        #expect(split.yaml == "a: 1")
        #expect(split.body == "# T\r\n")
    }

    @Test func aClosingLineAtTheEndLeavesAnEmptyBody() {
        #expect(FrontMatter.split("---\na: 1\n---") == ("a: 1", ""))
    }

    @Test(arguments: [
        "---\na: 1\n# never closed",
        "---\n\nSome prose between two rules\n\n---\n\nMore",
        "Intro\n---\na: 1\n---",
        "--- not a rule\na: 1\n---",
        "# Title",
        "",
    ])
    func textThatIsNotFrontMatterStaysWhole(text: String) {
        #expect(FrontMatter.split(text) == (nil, text))
    }
}
