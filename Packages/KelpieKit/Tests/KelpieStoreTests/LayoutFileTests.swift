import Foundation
@testable import KelpieCore
import KelpieStore
import Testing

@MainActor
struct LayoutFileTests {
    private let folder: URL
    private let url: URL
    private let session = SessionID(rawValue: "0123456789ab")!
    private let otherSession = SessionID(rawValue: "ba9876543210")!

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        url = folder.appendingPathComponent("Kelpie/layout.json")
    }

    private func terminal(_ number: Int, session: SessionID? = nil) -> SavedTerminal {
        SavedTerminal(id: TerminalID(rawValue: number), session: session ?? self.session, folder: "/f", title: "t", hasExited: false)
    }

    private func leaf(_ id: Int, _ tabs: [Int], selected: Int? = nil) -> PaneNode {
        .pane(Pane(id: PaneID(rawValue: id), tabs: tabs.map { TerminalID(rawValue: $0) }, selected: TerminalID(rawValue: selected ?? tabs[0])))
    }

    private func split(ratio: Double = 0.5, _ first: PaneNode, _ second: PaneNode) -> PaneNode {
        .split(.right, ratio: ratio, first: first, second: second)
    }

    private func space(_ root: PaneNode, focused: Int = 1, zoomed: Int? = nil, path: String? = nil) -> SavedSpace {
        let layout = PaneLayout(root: root, focused: PaneID(rawValue: focused), zoomed: zoomed.map { PaneID(rawValue: $0) })
        return SavedSpace(kind: path == nil ? .project : .worktree, folder: "/work/app", path: path, layout: layout)
    }

    private func layout(
        _ root: PaneNode? = nil, terminals: [SavedTerminal]? = nil, focused: Int = 1, zoomed: Int? = nil, counters: Int = 3,
    ) -> SavedLayout {
        let root = root ?? split(leaf(1, [1, 2]), leaf(2, [3]))
        return SavedLayout(
            lastTerminalID: counters,
            lastPaneID: counters,
            spaces: [space(root, focused: focused, zoomed: zoomed)],
            terminals: terminals ?? [terminal(1), terminal(2), terminal(3)],
        )
    }

    private func asides() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path).filter { $0.hasPrefix("layout.json.corrupt-") }
    }

    @Test func aLayoutSurvivesARelaunchAndIsWrittenTheSameWayEachTime() throws {
        let store = LayoutFile(url: url)
        try store.save(layout())
        let first = try Data(contentsOf: url)
        try store.save(layout())

        #expect(LayoutFile(url: url).load() == layout())
        #expect(try Data(contentsOf: url) == first)
    }

    @Test func aMissingFileLoadsAsNothing() {
        #expect(LayoutFile(url: url).load() == nil)
    }

    @Test func aCorruptFileIsKeptAsideAndSavingStillWorks() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        let store = LayoutFile(url: url)

        #expect(store.load() == nil)
        let aside = try #require(asides().first)
        #expect(try String(contentsOf: url.deletingLastPathComponent().appendingPathComponent(aside), encoding: .utf8) == "not json")
        try store.save(layout())
        #expect(LayoutFile(url: url).load() == layout())
    }

    @Test func aNewerFileIsLoadedButNeverOverwritten() throws {
        let newer = SavedLayout(version: SavedLayout.currentVersion + 1, lastTerminalID: 3, lastPaneID: 3, spaces: [], terminals: [terminal(1)])
        try LayoutFile(url: url).save(newer)
        let before = try Data(contentsOf: url)
        let store = LayoutFile(url: url)

        #expect(store.load() == newer)
        #expect(throws: LayoutStoreError.readOnly) { try store.save(layout()) }
        #expect(try Data(contentsOf: url) == before)
        #expect(try asides().isEmpty)
    }

    @Test func aNewerFileThatDoesNotDecodeIsStillNotOverwritten() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let body = Data(#"{"version":99,"shape":"unknown"}"#.utf8)
        try body.write(to: url)
        let store = LayoutFile(url: url)

        #expect(store.load() == nil)
        #expect(throws: LayoutStoreError.readOnly) { try store.save(layout()) }
        #expect(try Data(contentsOf: url) == body)
        #expect(try asides().isEmpty)
    }

    @Test func eachCheckoutAndVariantGetsItsOwnFile() {
        let home = "/Users/me"

        #expect(LayoutFile.resolve(environment: ["KELPIE_LAYOUT": "/tmp/l.json"], home: home, variant: "debug").url.path == "/tmp/l.json")
        #expect(
            LayoutFile.resolve(environment: [:], home: home, variant: "debug").url.path == "/Users/me/Library/Application Support/Kelpie/layout-debug.json",
        )
        #expect(LayoutFile.resolve(environment: ["KELPIE_LAYOUT": ""], home: home, variant: "release").url.lastPathComponent == "layout-release.json")
    }

    @Test func membershipChangesMustBeSavedAtOnce() {
        let base = layout()
        let moved = layout(split(leaf(1, [1]), leaf(2, [3, 2])))
        var newSpace = base
        newSpace.spaces.append(space(leaf(9, [3]), path: "/w/app/feature"))

        #expect(layout(terminals: base.terminals + [terminal(4)]).needsImmediateSave(from: base))
        #expect(layout(terminals: [terminal(1), terminal(2, session: otherSession), terminal(3)]).needsImmediateSave(from: base))
        #expect(moved.needsImmediateSave(from: base))
        #expect(newSpace.needsImmediateSave(from: base))
    }

    @Test func viewChangesCanWaitForTheNextSave() {
        let base = layout()
        var details = base
        details.terminals[0].title = "other"
        details.terminals[0].folder = "/elsewhere"
        details.terminals[0].hasExited = true

        #expect(!layout(focused: 2).needsImmediateSave(from: base))
        #expect(!layout(zoomed: 1).needsImmediateSave(from: base))
        #expect(!layout(split(ratio: 0.3, leaf(1, [1, 2]), leaf(2, [3]))).needsImmediateSave(from: base))
        #expect(!layout(split(leaf(1, [1, 2], selected: 2), leaf(2, [3]))).needsImmediateSave(from: base))
        #expect(!details.needsImmediateSave(from: base))
        #expect(!layout(counters: 9).needsImmediateSave(from: base))
    }
}
