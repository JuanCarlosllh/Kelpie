import Foundation
@testable import KelpieCore
import Testing

/// File tabs come back after a relaunch only while their file is there, and they never cost a terminal its ID.
struct LayoutDocumentTests {
    private func tab(_ number: Int) -> TabID {
        TabID(rawValue: number)
    }

    private func session(_ number: Int) -> SessionID {
        SessionID(rawValue: String(format: "%012x", number))!
    }

    private func terminal(_ number: Int) -> SavedTerminal {
        SavedTerminal(id: tab(number), session: session(number), folder: "/f", title: "t\(number)", hasExited: false)
    }

    private func file(_ number: Int, _ location: String, kind: TabKind = .file) -> SavedDocument {
        SavedDocument(id: tab(number), kind: kind, location: location)
    }

    private func record(_ number: Int) -> SessionRecord {
        SessionRecord(id: session(number), version: 1, hostPID: 10, childPID: 11, started: Date(timeIntervalSince1970: 0), folder: "/f", command: nil)
    }

    private func scratchpad(_ tabs: [Int]) -> SavedSpace {
        let pane = Pane(id: PaneID(rawValue: 1), tabs: tabs.map(tab), selected: tab(tabs[0]))
        return SavedSpace(kind: .scratchpad, folder: nil, path: nil, layout: PaneLayout(root: .pane(pane), focused: PaneID(rawValue: 1)))
    }

    private func restoring(_ layout: SavedLayout, running: [SessionRecord], files: Set<String>) -> LayoutRestore {
        layout.restoring(
            running: running,
            projects: [],
            home: "/h",
            documentExists: { $0.kind == .file && files.contains($0.location) },
            folderExists: { _ in true },
        )
    }

    @Test func aFileWrittenBeforeDocumentsExistedStillLoads() throws {
        let json = #"{"version":1,"lastTerminalID":0,"lastPaneID":0,"spaces":[],"terminals":[]}"#
        let layout = try JSONDecoder().decode(SavedLayout.self, from: Data(json.utf8))

        #expect(layout.documents.isEmpty)
    }

    @Test func documentsSurviveARoundTripAndTheVersionStaysOne() throws {
        let layout = SavedLayout(lastTerminalID: 2, lastPaneID: 1, spaces: [scratchpad([1, 2])], terminals: [terminal(1)], documents: [file(2, "/f/a.swift")])

        let data = try JSONEncoder().encode(layout)

        #expect(try JSONDecoder().decode(SavedLayout.self, from: data) == layout)
        #expect(try JSONDecoder().decode(SavedLayout.self, from: data).version == 1)
    }

    @Test func restoreKeepsAnExistingFileAndDropsAMissingOneAndAnUnknownKind() {
        let saved = SavedLayout(
            lastTerminalID: 4,
            lastPaneID: 1,
            spaces: [scratchpad([1, 2, 3, 4])],
            terminals: [terminal(1)],
            documents: [file(2, "/f/a.swift"), file(3, "/f/gone.swift"), file(4, "/f/a.swift", kind: TabKind(rawValue: "browser"))],
        )

        let result = restoring(saved, running: [record(1)], files: ["/f/a.swift"])

        #expect(result.layout.spaces.flatMap(\.layout.terminals) == [tab(1), tab(2)])
        #expect(result.layout.documents == [file(2, "/f/a.swift")])
    }

    @Test func aTerminalKeepsAnIDThatADocumentAlsoClaims() {
        let saved = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [scratchpad([1])], terminals: [terminal(1)], documents: [file(1, "/f/a.swift")])

        let result = restoring(saved, running: [record(1)], files: ["/f/a.swift"])

        #expect(result.layout.terminals.map(\.id) == [tab(1)])
        #expect(result.layout.documents.isEmpty)
    }

    @Test func anAdoptedSessionNeverTakesTheIDOfADocument() {
        let saved = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [scratchpad([1, 5])], terminals: [terminal(1)], documents: [file(5, "/f/a.swift")])

        let result = restoring(saved, running: [record(1), record(9)], files: ["/f/a.swift"])

        #expect(result.layout.terminals.map(\.id) == [tab(1), tab(6)])
    }

    @Test func aRestoredDocumentIsBackInItsPane() {
        let saved = SavedLayout(lastTerminalID: 2, lastPaneID: 1, spaces: [scratchpad([1, 2])], terminals: [terminal(1)], documents: [file(2, "/f/a.swift")])

        let workspace = Workspace(layout: restoring(saved, running: [record(1)], files: ["/f/a.swift"]).layout)

        #expect(workspace.terminals(in: .scratchpad) == [tab(1), tab(2)])
        #expect(workspace.document(tab(2)) == file(2, "/f/a.swift"))
    }

    @Test func onlyARegularFileCountsAsAFile() throws {
        let folder = NSTemporaryDirectory() + "kelpie-file-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: URL(filePath: "\(folder)/a.txt"))

        #expect(File.exists("\(folder)/a.txt"))
        #expect(!File.exists(folder))
        #expect(!File.exists("\(folder)/gone.txt"))
    }
}
