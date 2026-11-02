import KelpieCore
import Testing

/// Built from an array because a blank context line is a lone space, which a multi-line literal would make invisible.
private let realHunk = [
    "@@ -68,11 +68,13 @@ func checkHost(host string) error {",
    " \treturn nil",
    " }",
    " ",
    "-// uploadTokenTypes lists the credentials that can attach a file.",
    "+// uploadTokenTypes lists the credentials that can attach files.",
    "+// App user-to-server tokens are accepted for supported actors.",
    " var uploadTokenTypes = map[string]bool{",
    " \t\"gho_\": true,",
    " \t\"ghp_\": true,",
    "+\t\"ghu_\": true,",
    " \t\"github_pat_\": true,",
    " }",
    " ",
    " func newUploader() {",
].joined(separator: "\n")

/// What `git diff --no-index -- base.txt -` printed on 2026-11-02, file header included.
private let gitOutput = """
diff --git a/base.txt b/-
index d68dd40..0000000 100644
--- a/base.txt
+++ b/-
@@ -2 +2 @@ a
-b
+B
@@ -4,0 +5 @@ d
+e

"""

struct PatchParserTests {
    @Test func aHunkHeaderGivesBothStartsBothCountsAndTheEnclosingDeclaration() throws {
        let hunk = try #require(PatchParser.hunks(realHunk).first)
        #expect(hunk.oldStart == 68)
        #expect(hunk.oldCount == 11)
        #expect(hunk.newStart == 68)
        #expect(hunk.newCount == 13)
        #expect(hunk.context == "func checkHost(host string) error {")
    }

    @Test func anOmittedCountMeansOneLineAsInGitsOutput() throws {
        let hunk = try #require(PatchParser.hunks("@@ -3 +3 @@\n-old\n+new").first)
        #expect(hunk.oldCount == 1)
        #expect(hunk.newCount == 1)
        #expect(hunk.context == "")
    }

    /// A wrong number puts every line of the diff tab beside the wrong line of the file.
    @Test func lineNumbersAdvanceOnTheSideEachLineBelongsTo() throws {
        let lines = try #require(PatchParser.hunks(realHunk).first).lines
        #expect(lines.map { [$0.oldNumber, $0.newNumber] } == [
            [68, 68], [69, 69], [70, 70],
            [71, nil],
            [nil, 71], [nil, 72],
            [72, 73], [73, 74], [74, 75],
            [nil, 76],
            [75, 77], [76, 78], [77, 79], [78, 80],
        ])
    }

    @Test func numberingRestartsFromEachHunksOwnHeader() throws {
        let patch = """
        @@ -1,2 +1,2 @@
        -a
        +b
         c
        @@ -40,2 +40,3 @@ struct Widget {
         d
        +e
         f
        """
        let hunks = try PatchParser.hunks(patch)
        #expect(hunks.count == 2)
        #expect(hunks[1].lines.map(\.oldNumber) == [40, nil, 41])
        #expect(hunks[1].lines.map(\.newNumber) == [40, 41, 42])
    }

    @Test func eachLineKeepsItsKindAndItsTextWithoutThePrefix() throws {
        let lines = try #require(PatchParser.hunks("@@ -1,2 +1,2 @@\n keep\n-gone\n+here").first).lines
        #expect(lines.map(\.kind) == [.context, .removed, .added])
        #expect(lines.map(\.text) == ["keep", "gone", "here"])
    }

    @Test func theNoNewlineMarkerFlagsTheLineBeforeItAndIsNotALine() throws {
        let patch = "@@ -1 +1 @@\n-old\n\\ No newline at end of file\n+new\n\\ No newline at end of file"
        let lines = try #require(PatchParser.hunks(patch).first).lines
        #expect(lines.count == 2)
        #expect(lines.map(\.noNewlineAtEnd) == [true, true])
    }

    @Test func onlyTheLineBeforeTheMarkerIsFlagged() throws {
        let patch = "@@ -1,2 +1,2 @@\n a\n-old\n\\ No newline at end of file\n+new"
        let lines = try #require(PatchParser.hunks(patch).first).lines
        #expect(lines.map(\.noNewlineAtEnd) == [false, true, false])
    }

    @Test func aCarriageReturnFromAWindowsFileIsNotPartOfTheLine() throws {
        let lines = try #require(PatchParser.hunks("@@ -1 +1 @@\r\n-old\r\n+new\r").first).lines
        #expect(lines.map(\.text) == ["old", "new"])
    }

    @Test func aLineOpeningWithACombiningMarkKeepsItsPrefix() throws {
        let lines = try #require(PatchParser.hunks("@@ -1 +1 @@\n-a\n+\u{301}b").first).lines
        #expect(lines.map(\.kind) == [.removed, .added])
        #expect(lines[1].text == "\u{301}b")
    }

    @Test func anEmptyContextLineStillCountsTowardsTheHunk() throws {
        let lines = try #require(PatchParser.hunks("@@ -1,3 +1,3 @@\n a\n\n-b\n+c").first).lines
        #expect(lines.map(\.kind) == [.context, .context, .removed, .added])
        #expect(lines[1].text == "")
    }

    @Test func aTrailingNewlineAfterTheLastHunkIsNotOneMoreLine() throws {
        let lines = try #require(PatchParser.hunks("@@ -1 +1 @@\n-a\n+b\n").first).lines
        #expect(lines.count == 2)
    }

    @Test(arguments: [
        "@@ -x,1 +1 @@\n-a\n+b",
        "@@ -1 +1\n-a\n+b",
        "not a header\n-a",
        "@@ -1,3 +1,3 @@\n a\n-b",
        "@@ -1 +1 @@\n-a\n+b\n+c",
        "@@ -1 +1 @@\n?a\n+b",
    ])
    func aPatchThatCannotBeNumberedIsRefusedRatherThanDrawn(patch: String) {
        #expect(throws: PatchError.self) { try PatchParser.hunks(patch) }
    }

    @Test func gitsFileHeaderIsSkippedAndAnEmptySideCountsFromItsStart() throws {
        guard case let .hunks(hunks) = try PatchParser.body(ofGitDiff: gitOutput) else {
            Issue.record("no hunks")
            return
        }
        #expect(hunks.map(\.context) == ["a", "d"])
        #expect(hunks[0].lines.map { [$0.oldNumber, $0.newNumber] } == [[2, nil], [nil, 2]])
        #expect(hunks[1].lines.map { [$0.oldNumber, $0.newNumber] } == [[nil, 5]])
    }

    @Test func aBinaryFileIsNamedNotDrawn() throws {
        let output = "diff --git a/b.bin b/b.bin\nindex 1c5c1d1..2d9e3f0 100644\nBinary files a/b.bin and b/b.bin differ\n"
        #expect(try PatchParser.body(ofGitDiff: output) == .binary)
    }

    /// A revert, a mode change or a pure rename leaves the scope with no line to show, which the tab must say rather than draw blank.
    @Test(arguments: [
        "",
        "diff --git a/run.sh b/run.sh\nold mode 100644\nnew mode 100755\n",
        "diff --git a/old.txt b/new.txt\nsimilarity index 100%\nrename from old.txt\nrename to new.txt\n",
    ])
    func outputWithoutHunksHasNoTextChanges(output: String) throws {
        #expect(try PatchParser.body(ofGitDiff: output) == .noTextChanges)
    }

    @Test func aWindowsFileInGitOutputDrawsWithoutCarriageReturns() throws {
        let output = "diff --git a/w.txt b/w.txt\n--- a/w.txt\n+++ b/w.txt\n@@ -1 +1 @@\n-old\r\n+new\r\n"
        #expect(try PatchParser.body(ofGitDiff: output) == .hunks([Hunk(
            oldStart: 1,
            oldCount: 1,
            newStart: 1,
            newCount: 1,
            context: "",
            lines: [
                DiffLine(kind: .removed, oldNumber: 1, newNumber: nil, text: "old"),
                DiffLine(kind: .added, oldNumber: nil, newNumber: 1, text: "new"),
            ],
        )]))
    }

    @Test func aRemovedLineThatLooksLikeAHeaderStaysALine() throws {
        let output = "diff --git a/x.sql b/x.sql\n--- a/x.sql\n+++ b/x.sql\n@@ -1 +1 @@\n---- a/x.sql\n++++ b/x.sql\n"
        guard case let .hunks(hunks) = try PatchParser.body(ofGitDiff: output) else {
            Issue.record("no hunks")
            return
        }
        #expect(hunks[0].lines.map(\.text) == ["--- a/x.sql", "+++ b/x.sql"])
    }
}
