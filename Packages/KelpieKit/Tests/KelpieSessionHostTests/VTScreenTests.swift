import KelpieSessionHost
import Testing

struct VTScreenTests {
    @Test func aReplayedSnapshotHasTheSameTextCursorModesAndKeyboardFlags() {
        let screen = VTScreen(cols: 40, rows: 8, scrollbackBytes: 1 << 20)
        screen.write("shell \u{1B}[1;31mred\u{1B}[0m\r\n\u{1B}[?1049h\u{1B}[3;5H\u{1B}[38;5;208;44mvim\u{1B}[0m buffer\u{1B}[>1u\u{1B}[6;12H\u{1B}[32m")

        let copy = replay(screen, cols: 40, rows: 8)

        #expect(screen.cursor == (column: 11, row: 5))
        #expect(screen.isDECModeSet(1049))
        #expect(screen.kittyKeyboardFlags == 1)
        #expect(copy.text == screen.text)
        #expect(copy.cursor == screen.cursor)
        #expect(copy.isDECModeSet(1049))
        #expect(copy.kittyKeyboardFlags == screen.kittyKeyboardFlags)
        #expect(copy.snapshot() == screen.snapshot())
    }

    @Test func aSnapshotHoldsNoBellAndNeverLeavesTheClientInSynchronizedOutput() throws {
        let screen = VTScreen(cols: 40, rows: 8, scrollbackBytes: 1 << 20)
        screen.write("done\u{07}\u{1B}]2;title\u{07}\u{1B}]7;file://host/tmp\u{07}\u{1B}[?2026hframe")

        let snapshot = try #require(String(validating: screen.snapshot(), as: UTF8.self))

        #expect(!snapshot.utf8.contains(0x07))
        #expect(!snapshot.contains("\u{1B}[?2026h"))
        #expect(snapshot.contains("\u{1B}]7;file://host/tmp"))
        #expect(screen.isDECModeSet(2026))
    }

    @Test func aCursorPositionQueryIsAnsweredThroughOnReply() {
        let screen = VTScreen(cols: 80, rows: 24, scrollbackBytes: 0)
        var replies: [[UInt8]] = []
        screen.onReply = { replies.append($0) }

        screen.write("\u{1B}[5;9H\u{1B}[6n")

        #expect(replies == [Array("\u{1B}[5;9R".utf8)])
    }

    @Test func aResizeChangesTheSizeAndALaterSnapshotReplaysAtTheNewSize() {
        let screen = VTScreen(cols: 80, rows: 24, scrollbackBytes: 1 << 20)
        screen.write(numberedLines(1 ... 60, width: 70))

        screen.resize(cols: 50, rows: 12)
        let copy = replay(screen, cols: 50, rows: 12)

        #expect(screen.size == (cols: 50, rows: 12))
        #expect(copy.text == screen.text)
        #expect(copy.cursor == screen.cursor)
        #expect(copy.scrollbackRows == screen.scrollbackRows)
    }

    @Test func blankRowsBelowTheCursorStayOnScreenSoReplayDoesNotPullScrollbackDown() {
        let screen = VTScreen(cols: 80, rows: 24, scrollbackBytes: 1 << 20)
        screen.write(numberedLines(1 ... 60, width: 30) + "\r\n\u{1B}[H\u{1B}[2Jprompt$ ")

        let copy = replay(screen, cols: 80, rows: 24)

        #expect(screen.cursor == (column: 8, row: 0))
        #expect(copy.cursor == screen.cursor)
        #expect(copy.scrollbackRows == screen.scrollbackRows)
        #expect(copy.text == screen.text)
    }

    @Test func softWrappedLinesStillReflowWhenTheReplayedScreenIsResized() {
        let screen = VTScreen(cols: 20, rows: 6, scrollbackBytes: 1 << 20)
        screen.write("abc" + String(repeating: " ", count: 17) + "wrapped tail\r\nnext")
        let copy = replay(screen, cols: 20, rows: 6)

        screen.resize(cols: 40, rows: 6)
        copy.resize(cols: 40, rows: 6)

        #expect(copy.text == screen.text)
    }

    @Test func autowrapStaysOffAfterAReplayAndWrappedHistoryIsIntact() {
        let screen = VTScreen(cols: 20, rows: 6, scrollbackBytes: 1 << 20)
        screen.write(String(repeating: "w", count: 30) + "\r\n\u{1B}[?7l")

        let copy = replay(screen, cols: 20, rows: 6)

        #expect(!copy.isDECModeSet(7))
        #expect(copy.text == screen.text)
        #expect(copy.cursor == screen.cursor)
    }

    @Test func aFullFiftyMegabyteScrollbackIsSnapshottedAndReplayedInMeasuredTime() {
        let limit = 50_000_000
        let screen = VTScreen(cols: 160, rows: 48, scrollbackBytes: limit)
        let linesPerChunk = 10000
        let chunk = Array(numberedLines(1 ... linesPerChunk, width: 140, styled: true).utf8)
        var chunks = 0
        while chunks < 500 {
            let before = screen.scrollbackRows
            chunk.withUnsafeBytes { screen.write($0) }
            chunks += 1
            if screen.scrollbackRows < before + linesPerChunk / 2 { break }
        }

        let clock = ContinuousClock()
        var snapshot: [UInt8] = []
        let snapshotTime = clock.measure { snapshot = screen.snapshot() }
        let copy = VTScreen(cols: 160, rows: 48, scrollbackBytes: limit)
        let replayTime = clock.measure { snapshot.withUnsafeBytes { copy.write($0) } }
        print(
            "VTScreen 50 MB: \(chunks) chunks, \(screen.scrollbackRows) scrollback rows, \(snapshot.count) snapshot bytes,",
            "snapshot \(snapshotTime), replay \(replayTime), replayed rows \(copy.scrollbackRows)",
        )

        #expect(chunks < 500)
        #expect(copy.cursor == screen.cursor)
        #expect(copy.scrollbackRows > screen.scrollbackRows * 9 / 10)
    }

    private func replay(_ screen: VTScreen, cols: UInt16, rows: UInt16) -> VTScreen {
        let copy = VTScreen(cols: cols, rows: rows, scrollbackBytes: 1 << 20)
        screen.snapshot().withUnsafeBytes { copy.write($0) }
        return copy
    }

    private func numberedLines(_ numbers: ClosedRange<Int>, width: Int, styled: Bool = false) -> String {
        numbers.map { number in
            let label = styled ? "\u{1B}[1;3\(number % 8)m\(number)\u{1B}[0m " : "\(number) "
            return label + String(repeating: "x", count: width - "\(number) ".count)
        }.joined(separator: "\r\n")
    }
}

private extension VTScreen {
    func write(_ text: String) {
        Array(text.utf8).withUnsafeBytes { write($0) }
    }
}
