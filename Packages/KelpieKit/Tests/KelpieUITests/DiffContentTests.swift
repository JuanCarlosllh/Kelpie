import AppKit
import Foundation
import KelpieCore
@testable import KelpieEditor
import KelpieGit
@testable import KelpieUI
import Testing

@MainActor
struct DiffContentTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let repo: String
    private let kind: DiffKind

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()),
            create: true,
        )
        repo = try #require(Folder.realPath(temporary.path)) + "/app"
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        kind = DiffKind(changes: GitChanges { environment })
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        _ = try git("init", "-q", "-b", "main")
        try commit("one\ntwo\n", to: "a.txt")
        _ = try git("switch", "-q", "-c", "feature")
    }

    @discardableResult
    private func git(_ arguments: String...) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", repo] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func write(_ data: Data, to name: String) throws {
        try data.write(to: URL(fileURLWithPath: "\(repo)/\(name)"))
    }

    private func commit(_ text: String, to name: String) throws {
        try write(Data(text.utf8), to: name)
        try git("add", name)
        try git("commit", "-q", "-m", "write \(name)")
    }

    private func open(_ scope: DiffScope, at file: String? = nil) async throws -> DiffContent {
        let content = try #require(kind.open(DiffTarget(root: repo, scope: scope).location) {} as? DiffContent)
        content.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        content.scroll(to: file)
        await content.loaded()
        return content
    }

    /// Eighty lines each, so every file can reach the top of the tab.
    private func writeLongFiles(_ names: [String]) throws {
        for name in names {
            try write(Data((1 ... 80).map { "\(name) \($0)\n" }.joined().utf8), to: name)
        }
    }

    @Test func aReviewShowsEveryFileOfItsScope() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        try write(Data("new\n".utf8), to: "n.txt")

        let content = try await open(.uncommitted)

        #expect(content.paths == ["a.txt", "n.txt"])
        #expect(content.look.title == "uncommitted · 2 files")
        #expect(content.message == nil)
        #expect(content.surface?.textView.string == "M  a.txt  +1 −1\n@@ -1,2 +1,2 @@\none\ntwo\nTWO\n?  n.txt  +1 −0\n@@ -0,0 +1,1 @@\nnew\n")
        #expect(content.topFile == "a.txt")
    }

    @Test func aReviewOpensAtTheFileItWasAskedFor() async throws {
        try writeLongFiles(["a.txt", "b.txt", "c.txt"])

        let content = try await open(.uncommitted, at: "b.txt")

        #expect(content.topFile == "b.txt")
    }

    @Test func aFileThatIsNotInTheReviewOpensItAtTheTop() async throws {
        try writeLongFiles(["a.txt", "b.txt"])

        let content = try await open(.uncommitted, at: "gone.txt")

        #expect(content.topFile == "a.txt")
    }

    /// The last file is too short to reach the top, and Next must not loop back to the file the screen shows instead.
    @Test func previousAndNextStepFromTheFileTheyLastScrolledTo() async throws {
        try writeLongFiles(["a.txt", "b.txt"])
        try write(Data("short\n".utf8), to: "c.txt")
        let content = try await open(.uncommitted)

        content.step(by: 1)
        #expect(content.topFile == "b.txt")
        content.step(by: 1)
        #expect(content.topFile == "b.txt", "c.txt is too short to reach the top")
        content.step(by: 1)
        content.step(by: -1)

        #expect(content.topFile == "b.txt")
        content.step(by: -1)
        content.step(by: -1)
        #expect(content.topFile == "a.txt")
    }

    @Test func anEmptyReviewSaysSoAndIgnoresSteps() async throws {
        let content = try await open(.uncommitted)

        content.step(by: 1)

        #expect(content.message == "No changes in this scope.")
        #expect(content.surface == nil)
        #expect(content.topFile == nil)
        #expect(try content.text() == "")
    }

    /// While an agent writes, reloads arrive faster than reads finish. The last one must still land.
    @Test func reloadsInARowEndWithTheLatestWrite() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try await open(.uncommitted)

        try write(Data("one\nTWO\nthree\n".utf8), to: "a.txt")
        content.reload()
        content.reload()
        try write(Data("one\nTWO\nthree\nfour\n".utf8), to: "a.txt")
        content.reload()
        await content.loaded()

        #expect(content.surface?.textView.string.hasSuffix("three\nfour\n") == true)
    }

    @Test func aFailedReloadKeepsTheReviewAndSaysWhy() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try await open(.uncommitted)
        try FileManager.default.removeItem(atPath: "\(repo)/.git")

        content.reload()
        await content.loaded()

        #expect(content.paths == ["a.txt"])
        #expect(content.surface != nil)
        #expect(content.problem == "Not current: the folder is not in a git repository")
    }

    @Test func aFileTheReviewLeftOutLoadsWhenAskedAndStaysLoaded() async throws {
        let line = String(repeating: "x", count: 1023) + "\n"
        try write(Data(String(repeating: line, count: 5 * 1024).utf8), to: "a-big.txt")
        try write(Data(String(repeating: line, count: 4 * 1024).utf8), to: "b-big.txt")
        let content = try await open(.uncommitted)
        #expect(content.review?.files.last?.body == .leftOut)

        content.surface?.onShowFile?(1)
        await content.loaded()
        content.reload()
        await content.loaded()

        guard case .hunks? = content.review?.files.last?.body else {
            Issue.record("the file the user asked for went back to left out")
            return
        }
    }

    /// The text the socket returns is a real patch: reversed, it applies to the worktree it came from.
    /// Switching layout must keep the reader's place and the keys.
    @Test func switchingLayoutKeepsTheTopLineAndTheKeys() async throws {
        try writeLongFiles(["a.txt", "b.txt"])
        let content = try await open(.uncommitted)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = content.view
        let unified = try #require(content.surface as? DiffView)
        unified.scroll(toRow: unified.document.fileRows[1] + 30, offset: 0)
        let line = try #require(content.surface?.anchor?.newNumber)
        window.makeFirstResponder(content.focusTarget)

        content.show(.split)

        let split = try #require(content.surface as? SplitDiffView)
        #expect(content.topFile == "b.txt")
        #expect(split.anchor?.newNumber == line)
        #expect(content.focusTarget === split.new.textView)
        #expect(window.firstResponder === split.new.textView)

        content.show(.unified)

        #expect(content.surface is DiffView)
        #expect(content.surface?.anchor?.newNumber == line)
        #expect(window.firstResponder === content.focusTarget)
    }

    @Test func bothLayoutsGiveTheSamePatch() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try await open(.uncommitted)
        let unified = try content.text()

        content.show(.split)

        #expect(try content.text() == unified)
    }

    @Test func aLayoutSetWhileTheReviewLoadsAppliesWhenItArrives() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try #require(kind.open(DiffTarget(root: repo, scope: .uncommitted).location) {} as? DiffContent)

        content.show(.split)
        await content.loaded()

        #expect(content.surface is SplitDiffView)
        #expect(content.header.isSplit)
    }

    @Test func aRetargetedPreviewKeepsItsLayout() async throws {
        try commit("b\n", to: "b.txt")
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try await open(.uncommitted)
        content.show(.split)

        content.retarget(DiffTarget(root: repo, scope: .branch), file: nil)
        await content.loaded()

        #expect(content.surface is SplitDiffView)
    }

    /// The toggle writes the app-wide setting, so every review follows, and never switches its own tab alone.
    @Test func theHeaderToggleWritesTheSetting() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try await open(.uncommitted)
        var ran: [(CommandDescriptor, [String: String])] = []
        content.attach(as: TabID(rawValue: 7)) { ran.append(($0, $1)) }

        content.act(.layout(.split))

        #expect(ran.map(\.0) == [.setSetting])
        #expect(ran.first?.1 == ["key": "diff.layout", "value": "split"])
        #expect(content.surface is DiffView)
        #expect(!content.header.isSplit)
    }

    @Test func theTextIsAPatchGitTakes() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        try write(Data("new\n".utf8), to: "n.txt")
        try commit("b\n", to: "b.txt")
        try git("rm", "-q", "b.txt")
        let content = try await open(.uncommitted)
        let patch = URL(fileURLWithPath: "\(repo)/../review.patch")
        try content.text().write(to: patch, atomically: true, encoding: .utf8)

        try git("apply", "-R", "--check", patch.path)
    }

    @Test func aCommitsReviewIsTitledByItsShortHash() async throws {
        try commit("b\n", to: "b.txt")
        let hash = try git("rev-parse", "HEAD")

        let content = try await open(.commit(hash))

        #expect(content.look.title == "\(hash.prefix(7)) · 1 file")
    }

    @Test func aCommitAnAmendRemovedSaysItLeftTheBranch() async throws {
        try commit("b\n", to: "b.txt")
        let amended = try git("rev-parse", "HEAD")
        try git("commit", "-q", "--amend", "-m", "reworded")

        let content = try await open(.commit(amended))

        #expect(content.message == "This commit is no longer on the branch.")
    }

    @Test func aTabWhoseFolderIsGoneIsDroppedOnRestoreAndSaysSoWhenOpen() async throws {
        let location = DiffTarget(root: repo, scope: .branch).location
        try FileManager.default.removeItem(atPath: repo)

        #expect(!kind.exists(location))
        let content = try #require(kind.open(location) {} as? DiffContent)
        await content.loaded()
        #expect(content.message == "The folder is gone or is not a git repository.")
    }

    @Test func aRetargetedTabShowsTheOtherReviewAndAsksForANewTitle() async throws {
        try commit("b\n", to: "b.txt")
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        var titles = 0
        let content = try #require(kind.open(DiffTarget(root: repo, scope: .uncommitted).location) { titles += 1 } as? DiffContent)
        await content.loaded()

        content.retarget(DiffTarget(root: repo, scope: .branch), file: "b.txt")
        await content.loaded()

        #expect(content.look.title == "branch · 2 files")
        #expect(content.paths == ["a.txt", "b.txt"])
        #expect(titles > 0)
    }

    /// A layout saved before reviews named one file, and the tab restores as that file's review.
    @Test func aLocationSavedWithAFileOpensItsReview() async throws {
        try writeLongFiles(["a.txt", "b.txt"])
        let content = try #require(kind.open("diff:\(repo)?file=b.txt&scope=uncommitted") {} as? DiffContent)
        content.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        await content.loaded()

        #expect(content.target == DiffTarget(root: repo, scope: .uncommitted))
        #expect(content.topFile == "b.txt")
    }
}

extension DiffContentTests {
    /// The window styles a review right after it opens, before its read arrives, so the surface it builds later must take it.
    @Test func aStyleSetBeforeTheReviewArrivesReachesItsSurface() async throws {
        try commit("a\n", to: "a.txt")
        try write(Data("b\n".utf8), to: "a.txt")
        let content = try #require(kind.open(DiffTarget(root: repo, scope: .uncommitted).location) {} as? DiffContent)
        content.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        var settings = EditorSettings()
        settings.fontSize = 20

        content.apply(EditorStyle(settings: settings))
        await content.loaded()

        #expect(content.surface?.textView.font?.pointSize == 20)
    }

    /// The text is what git apply takes, so hiding whitespace on screen must keep it in the patch.
    @Test func withWhitespaceIgnoredTheTextIsStillAPatchGitApplyTakes() async throws {
        try write(Data("one\n  two\n".utf8), to: "a.txt")
        let content = try #require(kind.open(DiffTarget(root: repo, scope: .uncommitted).location) {} as? DiffContent)
        content.apply(DiffOptions(contextLines: 3, ignoresWhitespace: true))
        await content.loaded()
        let patch = URL(fileURLWithPath: "\(repo)/../whitespace.patch")
        try content.text().write(to: patch, atomically: true, encoding: .utf8)

        #expect(content.review?.files.first?.body == .whitespaceOnly)
        _ = try git("apply", "-R", "--check", patch.path)
    }

    @Test func newOptionsReadTheReviewAgain() async throws {
        let numbers = (1 ... 20).map { "line \($0)\n" }.joined()
        try commit(numbers, to: "a.txt")
        try write(Data(numbers.replacingOccurrences(of: "line 10\n", with: "line ten\n").utf8), to: "a.txt")
        let content = try await open(.uncommitted)
        let three = try content.text()

        content.apply(DiffOptions(contextLines: 1, ignoresWhitespace: false))
        await content.loaded()

        #expect(try content.text().count < three.count)
        #expect(try content.text().contains(" line 9\n-line 10\n+line ten\n line 11\n"))
    }
}
