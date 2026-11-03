import Foundation
import KelpieCore
import Testing

/// Side by side shows a removed line next to the line that replaced it, so pairs must follow the hunk and never cross context.
struct LinePairsTests {
    private func pairs(_ patch: String) throws -> [LinePair] {
        try #require(PatchParser.hunks(patch).first).pairs
    }

    @Test func aContextLinePairsWithItself() throws {
        let pairs = try pairs("@@ -1 +1 @@\n same\n")

        #expect(pairs.count == 1)
        #expect(pairs[0].old?.text == "same")
        #expect(pairs[0].new?.text == "same")
        #expect(pairs[0].old?.oldNumber == 1)
        #expect(!pairs[0].isChange)
    }

    @Test func aRunPairsItsRemovedAndAddedLinesInOrderAndLeavesTheRestAlone() throws {
        let pairs = try pairs("@@ -1,2 +1,3 @@\n-let a = 1\n-let b = 2\n+var a = 1\n+var b = 2\n+var c = 3\n")

        #expect(pairs.map { $0.old?.text } == ["let a = 1", "let b = 2", nil])
        #expect(pairs.map { $0.new?.text } == ["var a = 1", "var b = 2", "var c = 3"])
        #expect(pairs[0].oldWords == [NSRange(location: 0, length: 3)])
        #expect(pairs[0].newWords == [NSRange(location: 0, length: 3)])
        #expect(pairs[2].newWords.isEmpty)
        #expect(!pairs.contains { !$0.isChange })
    }

    @Test func aRemovedOnlyRunGivesOldLinesAlone() throws {
        let pairs = try pairs("@@ -1,2 +0,0 @@\n-one\n-two\n")

        #expect(pairs.map { $0.old?.text } == ["one", "two"])
        #expect(pairs.allSatisfy { $0.new == nil && $0.oldWords.isEmpty })
    }

    @Test func contextEndsARunSoLinesNeverPairAcrossIt() throws {
        let pairs = try pairs("@@ -1,2 +1,2 @@\n-a = 1\n keep\n+a = 2\n")

        #expect(pairs.map { $0.old?.text } == ["a = 1", "keep", nil])
        #expect(pairs.map { $0.new?.text } == [nil, "keep", "a = 2"])
    }
}
