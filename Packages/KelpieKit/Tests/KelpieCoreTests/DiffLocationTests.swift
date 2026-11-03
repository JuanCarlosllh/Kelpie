import KelpieCore
import Testing

struct DiffLocationTests {
    @Test(arguments: [
        DiffTarget(root: "/w/app/feature", scope: .uncommitted),
        DiffTarget(root: "/w/my app & R=1", scope: .branch),
        DiffTarget(root: "/w/app", scope: .commit("9f8e7d6")),
    ])
    func aLocationReadsBackAsTheSameReviewWithNoFile(target: DiffTarget) throws {
        let parsed = try #require(DiffTarget.parse(target.location))
        #expect(parsed.target == target)
        #expect(parsed.file == nil)
    }

    /// An open tab is found by comparing locations, so one review always writes the same string, whatever file it shows.
    @Test func theSameReviewAlwaysWritesTheSameLocation() {
        let target = DiffTarget(root: "/w/app", scope: .commit("abc1234"))
        #expect(target.location == "diff:/w/app?scope=commit&commit=abc1234")
    }

    /// Layouts saved before reviews named one file, which now only says where to scroll.
    @Test func aLocationWithAFileReadsAsItsScopesReviewAndTheFile() throws {
        let parsed = try #require(DiffTarget.parse("diff:/w/app?file=docs/R%26D%20notes%3D1.md&scope=commit&commit=9f8e7d6"))
        #expect(parsed.target == DiffTarget(root: "/w/app", scope: .commit("9f8e7d6")))
        #expect(parsed.file == "docs/R&D notes=1.md")
    }

    @Test(arguments: [
        "file:/w/app?scope=branch",
        "diff:w/app?scope=branch",
        "diff:/w/app",
        "diff:/w/app?scope=everything",
        "diff:/w/app?scope=commit",
    ])
    func aLocationThatNamesNoReviewIsRefused(location: String) {
        #expect(DiffTarget.parse(location) == nil)
    }
}
