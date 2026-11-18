import KelpieCore
import Testing

struct SidebarSearchTests {
    // Catches: a query of two words that needs both in the same text, so "kelpie sidebar" misses a worktree of Kelpie
    @Test func eachWordMayMatchADifferentText() {
        let search = SidebarSearch("kelpie side")

        #expect(search.matches(["Kelpie", "project-sidebar"]))
        #expect(!search.matches(["Kelpie", "main"]))
    }

    @Test func caseAndAccentsAreIgnored() {
        #expect(SidebarSearch("CAFE").matches(["café-menu"]))
    }

    @Test(arguments: ["", "   "])
    func aBlankQueryIsEmpty(query: String) {
        #expect(SidebarSearch(query).isEmpty)
    }

    // Catches: a highlight on only the first occurrence, or two runs drawn over one overlap
    @Test func rangesCoverEveryOccurrenceAndJoinOverlaps() {
        let text = "side-sidebar"
        let ranges = SidebarSearch("side debar").ranges(in: text)

        #expect(ranges.map { String(text[$0]) } == ["side", "sidebar"])
    }

    @Test func aWordThatIsAbsentHighlightsNothing() {
        #expect(SidebarSearch("zzz").ranges(in: "main").isEmpty)
    }

    @Test func theRequestFocusesOrSetsTheText() throws {
        #expect(try SidebarSearchRequest(arguments: [:]).query == nil)
        #expect(try SidebarSearchRequest(arguments: ["query": "kel"]).query == "kel")
    }

    @Test func theRequestRefusesUnknownArguments() {
        #expect(throws: CommandError.self) { try SidebarSearchRequest(arguments: ["close": "true"]) }
    }
}
