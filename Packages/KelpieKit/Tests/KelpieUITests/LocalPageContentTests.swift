import AppKit
import KelpieCore
@testable import KelpieUI
import Testing
import WebKit

/// A file opened from the Files section shows in a browser tab that reads the folder of its space and nothing outside it.
@MainActor
struct LocalPageContentTests {
    private let base: String
    private let space: String
    private let window: NSWindow
    private let kind = BrowserKind(store: .nonPersistent())

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        base = temporary.path
        space = base + "/space"
        try FileManager.default.createDirectory(atPath: space + "/docs", withIntermediateDirectories: true)
        try Self.write("<title>Local</title><script src=inside.js></script><script src=../outside.js></script>", to: space + "/index.html")
        try Self.write("window.inside = true", to: space + "/inside.js")
        try Self.write("window.outside = true", to: base + "/outside.js")
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
    }

    private static func write(_ text: String, to path: String) throws {
        try Data(text.utf8).write(to: URL(filePath: path))
    }

    private func show(_ content: BrowserContent) {
        content.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(content.view)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 250 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func aFilePageReadsTheFolderOfItsSpaceAndNothingOutsideIt() async throws {
        let content = try kind.content(at: URL(filePath: space + "/index.html").absoluteString, folder: space) {}
        defer { content.end() }
        show(content)

        #expect(await eventually { content.title == "Local" && !content.isLoading })
        let read = try await content.webView.evaluateJavaScript("[window.inside === true, window.outside === true]") as? [Bool]
        #expect(read == [true, false])
    }

    @Test func aFilePageFollowsLinksInsideItsFolderAndRefusesTheRest() async throws {
        let content = try kind.content(at: URL(filePath: space + "/index.html").absoluteString, folder: space) {}
        defer { content.end() }
        let inside = URL(filePath: space + "/docs/guide.html")
        let outside = URL(filePath: base + "/outside.js")

        let followed = await content.navigation.webView(content.webView, decidePolicyFor: LinkClick(url: inside, type: .linkActivated))
        let refused = await content.navigation.webView(content.webView, decidePolicyFor: LinkClick(url: outside, type: .linkActivated))

        #expect(followed == .allow && refused == .cancel)
        #expect(content.problem == "Kelpie does not open file links.")
    }

    @Test func aSavedFilePageComesBackOnlyWithTheFolderOfItsSpaceAround() throws {
        let location = URL(filePath: space + "/index.html").absoluteString

        let restored = try kind.content(at: location, folder: space) {}
        defer { restored.end() }

        #expect(restored.location == location && restored.folder == space)
        #expect(throws: CommandError.self) { try kind.content(at: location) {} }
        #expect(throws: CommandError.self) { try kind.content(at: location, folder: space + "/docs") {} }
    }

    @Test func aSavedFilePageWhoseFileIsGoneIsDroppedAtLaunch() throws {
        let location = URL(filePath: space + "/index.html").absoluteString
        #expect(kind.exists(location))

        try FileManager.default.removeItem(atPath: space + "/index.html")

        #expect(!kind.exists(location))
    }

    @Test func aFilePageWithoutATitleIsNamedAfterItsFile() throws {
        try Self.write("plain text", to: space + "/notes.txt")
        let content = try kind.content(at: URL(filePath: space + "/notes.txt").absoluteString, folder: space) {}
        defer { content.end() }

        #expect(content.title == "notes.txt")
    }

    @Test func aWebTabNeverLoadsAFile() async throws {
        let content = try kind.content(at: BrowserAddress.blank) {}
        defer { content.end() }
        let file = URL(filePath: space + "/index.html")

        let policy = await content.navigation.webView(content.webView, decidePolicyFor: LinkClick(url: file, type: .linkActivated))

        #expect(policy == .cancel)
        #expect(content.folder == nil)
    }
}
