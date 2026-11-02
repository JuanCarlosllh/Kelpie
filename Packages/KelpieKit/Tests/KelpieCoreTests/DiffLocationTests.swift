import KelpieCore
import Testing

struct DiffLocationTests {
    @Test(arguments: [
        DiffTarget(root: "/w/app/feature", path: "Sources/a.swift", scope: .uncommitted),
        DiffTarget(root: "/w/my app", path: "docs/R&D notes=1.md", scope: .branch),
        DiffTarget(root: "/w/app", path: "b c.txt", scope: .commit("9f8e7d6")),
    ])
    func aLocationReadsBackAsTheSameTarget(target: DiffTarget) {
        #expect(DiffTarget(location: target.location) == target)
    }

    /// An open tab is found by comparing locations, so one target always writes the same string.
    @Test func theSameTargetAlwaysWritesTheSameLocation() {
        let target = DiffTarget(root: "/w/app", path: "a.txt", scope: .commit("abc1234"))
        #expect(target.location == "diff:/w/app?file=a.txt&scope=commit&commit=abc1234")
    }

    @Test(arguments: [
        "file:/w/app?file=a.txt&scope=branch",
        "diff:w/app?file=a.txt&scope=branch",
        "diff:/w/app?scope=branch",
        "diff:/w/app?file=a.txt&scope=everything",
        "diff:/w/app?file=a.txt&scope=commit",
    ])
    func aLocationThatNamesNoDiffIsRefused(location: String) {
        #expect(DiffTarget(location: location) == nil)
    }
}
