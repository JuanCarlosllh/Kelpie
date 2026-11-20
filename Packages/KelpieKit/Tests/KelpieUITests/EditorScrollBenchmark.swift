import AppKit
import KelpieCore
@testable import KelpieEditor
@testable import KelpieUI
import Testing

private let environment = ProcessInfo.processInfo.environment

/// Scrolls a 20,000-line file in a real window and prints the main thread's busy time per frame. It runs only with `KELPIE_BENCH=1`.
/// `new` is a file the branch added, with one change mark over every line, and `edited` has a mark every 40 lines.
@MainActor
struct EditorScrollBenchmark {
    private static let lineCount = 20000

    @Test(.enabled(if: environment["KELPIE_BENCH"] != nil), arguments: ["new", "edited"])
    func scroll(_ scenario: String) {
        let editor = EditorView(file: TextFile(path: "/tmp/bench.swift", text: Self.source))
        editor.changeMarks = scenario == "new"
            ? [LineMark(kind: .added, line: 1, count: Self.lineCount, oldLines: [])]
            : stride(from: 10, to: Self.lineCount, by: 40).map { LineMark(kind: .changed, line: $0, count: 3, oldLines: []) }
        let bench = ScrollBench(content: editor)
        defer { bench.close() }
        bench.settle()

        for (name, step) in [("fling-down", 90.0), ("fling-up", -90.0), ("slow-down", 12.0), ("slow-up", -12.0)] {
            let frames = bench.scroll(by: step, frames: step.magnitude > 50 ? 700 : 500)
            print("BENCH editor-\(scenario) \(name) \(ScrollBench.summary(of: frames)) \(bench.slowReport())")
        }
    }

    private static let source = (0 ..< lineCount / 4).map { index in
        """
        /// Reads line \(index) of the transcript, so the window keeps its rows.
        func read\(index)(of transcript: String, window: Int = \(index)) async throws -> [String] {
            return try await reader.read(line: \(index), of: transcript, window: .sliding("value \(index)"))
        }
        """
    }.joined(separator: "\n")
}
