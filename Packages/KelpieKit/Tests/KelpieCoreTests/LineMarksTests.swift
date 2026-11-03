import KelpieCore
import Testing

struct LineMarksTests {
    private func marks(_ patch: String) throws -> [LineMark] {
        try LineMarks.marks(from: PatchParser.hunks(patch))
    }

    @Test func anInsertionMarksItsLinesAdded() throws {
        #expect(try marks("@@ -0,0 +1,2 @@\n+a\n+b\n") == [LineMark(kind: .added, line: 1, count: 2, oldLines: [])])
    }

    @Test func aReplacementMarksTheNewLinesChangedAndKeepsTheOldText() throws {
        #expect(try marks("@@ -3 +3,2 @@\n-old\n+new\n+more\n") == [LineMark(kind: .changed, line: 3, count: 2, oldLines: ["old"])])
    }

    /// git names the new line after which the old lines were, so the marker sits below it.
    @Test func aRemovalSitsBelowTheLineBeforeIt() throws {
        #expect(try marks("@@ -5,2 +4,0 @@\n-x\n-y\n") == [LineMark(kind: .removed, line: 4, count: 0, oldLines: ["x", "y"])])
        #expect(try marks("@@ -1 +0,0 @@\n-top\n") == [LineMark(kind: .removed, line: 0, count: 0, oldLines: ["top"])])
    }

    @Test func eachHunkIsOneMark() throws {
        #expect(try marks("@@ -0,0 +1 @@\n+a\n@@ -9 +10 @@\n-b\n+c\n").map(\.kind) == [.added, .changed])
    }
}
