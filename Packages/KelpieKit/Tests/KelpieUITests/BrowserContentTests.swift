import AppKit
import KelpieCore
@testable import KelpieUI
import Testing
import WebKit

/// A dev server's page must show, follow navigation, say why it failed, and lose its data when the user clears it.
@MainActor
struct BrowserContentTests {
    private let server: LoopbackServer
    private let window: NSWindow
    private let store = WKWebsiteDataStore.nonPersistent()

    init() async throws {
        server = try await LoopbackServer(routes: [
            "/": .init(body: "<title>Home</title><p>Welcome home</p><a id=next href=/next>next</a>"),
            "/next": .init(body: "<title>Next</title><p>Second page</p>"),
            "/untitled": .init(body: "<p>No title</p>"),
            "/route": .init(body: "<title>Route</title><script>history.pushState({}, '', '/route/deep')</script>"),
            "/cookie": .init(headers: ["Content-Type": "text/html", "Set-Cookie": "session=abc; Path=/"], body: "<title>Cookie</title>"),
            "/popup": .init(body: "<title>Opener</title>"),
            "/slow": .init(body: "", hangs: true),
            "/agent": .init(body: "", echoesUserAgent: true),
            "/file": .init(headers: ["Content-Type": "text/plain", "Content-Disposition": "attachment; filename=a.txt"], body: "data"),
        ])
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
    }

    private func open(_ location: String, shown: Bool = true) throws -> BrowserContent {
        let content = try #require(BrowserKind(store: store).open(location) {} as? BrowserContent)
        content.view.frame = window.contentView!.bounds
        if shown { window.contentView!.addSubview(content.view) }
        return content
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 250 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func theTabFollowsThePageTitleAndAddress() async throws {
        let content = try open(server.url("/").absoluteString)
        defer { content.end() }

        #expect(await eventually { content.title == "Home" })
        #expect(content.location == server.url("/").absoluteString)
        #expect(content.look.symbol == "globe")
        content.load(server.url("/untitled"))
        #expect(await eventually { content.location == server.url("/untitled").absoluteString && !content.isLoading })
        #expect(content.title == "127.0.0.1")
    }

    @Test func aBlankTabIsANewTab() throws {
        let content = try open(BrowserAddress.blank)
        defer { content.end() }

        #expect(content.title == "New Tab")
        #expect(content.location == BrowserAddress.blank)
    }

    /// Single-page apps change the address without a navigation, and the layout must keep the route the user is on.
    @Test func aScriptRouteChangeMovesTheLocation() async throws {
        let content = try open(server.url("/route").absoluteString)
        defer { content.end() }

        #expect(await eventually { content.location.hasSuffix("/route/deep") })
    }

    @Test func backForwardAndReloadMoveThePage() async throws {
        let content = try open(server.url("/").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Home" })

        content.load(server.url("/next"))
        #expect(await eventually { content.title == "Next" })
        content.back()
        #expect(await eventually { content.title == "Home" })
        content.forward()
        #expect(await eventually { content.title == "Next" })
        content.reload()
        #expect(await eventually { !content.isLoading && content.title == "Next" })
        content.forward()
        #expect(content.location == server.url("/next").absoluteString)
    }

    @Test func stopEndsALoadThatNeverAnswersWithoutCallingItAFailure() async throws {
        let content = try open(server.url("/").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Home" })

        content.load(server.url("/slow"))
        #expect(content.isLoading)
        try await Task.sleep(for: .milliseconds(300))
        content.stop()

        #expect(await eventually { !content.isLoading })
        #expect(content.problem == nil)
        #expect(content.title == "Home")
    }

    @Test func aRefusedConnectionSaysWhyAndKeepsThePage() async throws {
        let content = try open(server.url("/").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Home" })
        let closed = try await LoopbackServer(routes: [:])
        let url = closed.url("/")
        closed.stop()

        content.load(url)

        #expect(await eventually { content.problem != nil })
        #expect(content.title == "Home")
    }

    @Test func theTextIsThePageTextOnceLoaded() async throws {
        let content = try open(server.url("/").absoluteString, shown: false)
        defer { content.end() }
        #expect(try content.text() == "")

        window.contentView?.addSubview(content.view)

        #expect(await eventually { (try? content.text())?.contains("Welcome home") == true })
    }

    /// Google serves a stub page to WebKit's own user agent, so a tab must send the one Safari sends.
    @Test func aPageGetsSafarisUserAgent() async throws {
        let version = try #require(Bundle(path: "/Applications/Safari.app")?.infoDictionary?["CFBundleShortVersionString"] as? String)
        let safari = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(version) Safari/605.1.15"
        let content = try open(server.url("/agent").absoluteString)
        defer { content.end() }

        #expect(await eventually { (try? content.text())?.isEmpty == false })
        let sent = try content.text().trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(sent == safari)
    }

    /// Restoring many tabs must not start a web process for each before the user looks at it.
    @Test func aTabLoadsOnlyWhenItFirstShows() async throws {
        let content = try open(server.url("/").absoluteString, shown: false)
        defer { content.end() }

        #expect(content.webView.url == nil)
        #expect(content.location == server.url("/").absoluteString)
        content.view.isHidden = true
        window.contentView?.addSubview(content.view)
        #expect(content.webView.url == nil)
        content.view.isHidden = false

        #expect(await eventually { content.title == "Home" })
    }

    @Test func clearingDataRemovesTheCookiesThePageSet() async throws {
        let content = try open(server.url("/cookie").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Cookie" })
        #expect(await store.httpCookieStore.allCookies().isEmpty == false)

        await content.clearData()

        #expect(await store.httpCookieStore.allCookies().isEmpty)
    }

    @Test func aDownloadIsRefusedWithANote() async throws {
        let content = try open(server.url("/").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Home" })

        content.load(server.url("/file"))

        #expect(await eventually { content.problem == "Kelpie does not download files." })
        #expect(content.title == "Home")
    }

    @Test func aBrokenSavedAddressOpensBlank() throws {
        let content = try open("javascript:alert(1)")
        defer { content.end() }
        #expect(content.location == BrowserAddress.blank)
    }

    /// Sign-in flows open a popup that talks back to its opener and closes itself, so the popup must be a real WebKit window.
    @Test func aPopupGetsWebKitsConfigurationKeepsItsOpenerAndClosesItself() async throws {
        let content = try open(server.url("/popup").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Opener" })
        var popup: BrowserContent?
        var closed = false
        content.onPopup = { configuration in
            let opened = BrowserContent(location: BrowserAddress.blank, configuration: configuration) {}
            opened.onClose = { closed = true }
            popup = opened
            return opened.webView
        }

        _ = try await content.webView.evaluateJavaScript("window.open('/next', '_blank'); 'opened'")

        #expect(await eventually { popup?.title == "Next" })
        let child = try #require(popup)
        defer { child.end() }
        #expect(try await child.webView.evaluateJavaScript("window.opener !== null") as? Bool == true)
        let agent = try await child.webView.evaluateJavaScript("navigator.userAgent") as? String
        #expect(agent?.hasSuffix(" Safari/605.1.15") == true)
        _ = try await child.webView.evaluateJavaScript("window.close(); 'closing'")
        #expect(await eventually { closed })
    }

    @Test func aPopupWithoutAWindowToHoldItIsRefused() async throws {
        let content = try open(server.url("/popup").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Opener" })

        let opened = try await content.webView.evaluateJavaScript("window.open('/next', '_blank') === null")

        #expect(opened as? Bool == true)
    }

    /// A page waits for its dialog, so a tab that is not on screen must answer at once instead of hanging the page.
    @Test func aDialogInATabThatIsNotOnScreenIsAnsweredAtOnce() async throws {
        let content = try open(server.url("/").absoluteString)
        defer { content.end() }
        #expect(await eventually { content.title == "Home" })
        content.view.isHidden = true

        let alert = try await content.webView.evaluateJavaScript("alert('hi'); 'answered'")
        let confirmed = try await content.webView.evaluateJavaScript("confirm('sure?')")
        let prompted = try await content.webView.evaluateJavaScript("prompt('name?', 'x') === null")

        #expect(alert as? String == "answered")
        #expect(confirmed as? Bool == false)
        #expect(prompted as? Bool == true)
    }

    /// ⌘-click and middle click open the link in a new tab and leave the page; a plain click loads in place.
    @Test(arguments: [
        (NSEvent.ModifierFlags.command, 0, true), (NSEvent.ModifierFlags(), 2, true), (NSEvent.ModifierFlags(), 0, false), (.shift, 0, false),
    ])
    func aCommandOrMiddleClickOnALinkOpensANewTab(modifiers: NSEvent.ModifierFlags, button: Int, opens: Bool) async throws {
        let content = try open(BrowserAddress.blank)
        defer { content.end() }
        var opened: [URL] = []
        content.onOpen = { opened.append($0) }
        let link = server.url("/next")

        let policy = await content.navigation.webView(
            content.webView, decidePolicyFor: LinkClick(url: link, type: .linkActivated, modifiers: modifiers, button: button),
        )

        #expect(opened == (opens ? [link] : []))
        #expect(policy == (opens ? .cancel : .allow))
    }

    @Test func aClickedMailLinkOpensWithTheSystemAndAScriptedOneIsRefused() async throws {
        let content = try open(BrowserAddress.blank)
        defer { content.end() }
        var external: [URL] = []
        content.navigation.openExternally = { external.append($0) }
        let mail = try #require(URL(string: "mailto:dev@example.com"))

        let clicked = await content.navigation.webView(content.webView, decidePolicyFor: LinkClick(url: mail, type: .linkActivated))
        let scripted = await content.navigation.webView(content.webView, decidePolicyFor: LinkClick(url: mail, type: .other))

        #expect(clicked == .cancel && scripted == .cancel)
        #expect(external == [mail])
        #expect(content.problem == "Kelpie does not open mailto links.")
    }

    /// Catches: a failed first load leaves location at about:blank, so the tab saves as New Tab and the typed URL is lost.
    @Test func aFirstLoadThatFailsKeepsItsAddressAndReloadTriesAgain() async throws {
        let content = try open(BrowserAddress.blank)
        defer { content.end() }
        let closed = try await LoopbackServer(routes: [:])
        let url = closed.url("/")
        closed.stop()

        content.load(url)

        #expect(await eventually { content.problem != nil })
        #expect(content.location == url.absoluteString)
        content.reload()
        #expect(await eventually { content.isLoading || content.problem != nil })
    }

    /// Catches: a tab that ends with a dialog open leaves its page waiting for an answer, so the web process never lets go.
    @Test func aTabThatEndsWithADialogOpenAnswersItAndLeavesNoSheet() async throws {
        let content = try open(server.url("/").absoluteString)
        #expect(await eventually { content.title == "Home" })
        final class Flag: @unchecked Sendable { var answered = false }
        let flag = Flag()
        Task { @MainActor in
            _ = try? await content.webView.evaluateJavaScript("alert('hold'); 'done'")
            flag.answered = true
        }
        #expect(await eventually { window.attachedSheet != nil })

        content.end()

        #expect(await eventually { flag.answered })
        #expect(await eventually { window.attachedSheet == nil })
    }

    @Test("Catches: a navigation or a pushState leaves the saved tab location on the old page")
    func theWindowHearsEveryNewLocationOnce() async throws {
        let content = try open(server.url("/").absoluteString)
        defer { content.end() }
        var reported: [String] = []
        content.onLocation = { reported.append($0) }

        content.load(server.url("/next"))
        #expect(await eventually { reported.last == server.url("/next").absoluteString })
        content.load(server.url("/route"))
        #expect(await eventually { reported.last == server.url("/route/deep").absoluteString })
        #expect(Set(reported).count == reported.count)
    }
}

/// A navigation action as WebKit hands it to the policy method, for clicks that tests cannot send to a web view.
private final class LinkClick: WKNavigationAction {
    private let url: URL
    private let type: WKNavigationType
    private let modifiers: NSEvent.ModifierFlags
    private let button: Int

    init(url: URL, type: WKNavigationType, modifiers: NSEvent.ModifierFlags = [], button: Int = 0) {
        self.url = url
        self.type = type
        self.modifiers = modifiers
        self.button = button
    }

    override var request: URLRequest {
        URLRequest(url: url)
    }

    override var navigationType: WKNavigationType {
        type
    }

    override var modifierFlags: NSEvent.ModifierFlags {
        modifiers
    }

    override var buttonNumber: Int {
        button
    }
}
