import AppKit
import KelpieCore
@testable import KelpieUI
import Testing
import WebKit

/// Popups of web pages and of extension pages, built by the same BrowserKind.popup the window uses.
extension ExtensionPagesTests {
    func collectPopups(of opener: BrowserContent) {
        opener.webView.configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        opener.onOpen = { [weak self] in self?.popupOpens.append($0) }
        opener.onPopup = { [weak self] configuration in
            guard let self else { return nil }
            let content = BrowserKind(store: host.store, host: host).popup(configuration, openedBy: opener) {}
            content.onOpen = { [weak self] in self?.popupOpens.append($0) }
            content.view.frame = window.contentView!.bounds
            window.contentView!.addSubview(content.view)
            tabs[TabID(rawValue: (tabs.keys.map(\.rawValue).max() ?? 0) + 1)] = content
            popups.append(content)
            collectPopups(of: content)
            return content.webView
        }
    }

    @Test("Catches: a popup of a web page built as an extension page or left unwired, so the page shows blank or refused")
    func aPopupOfAWebPageLoadsTheWebPage() async throws {
        let opener = try #require(try tabs[open(server.url("/").absoluteString)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Plain" })

        _ = try await opener.webView.evaluateJavaScript("window.open('\(server.url("/").absoluteString)'); 1")

        #expect(await eventually { popups.first?.title == "Plain" })
        #expect(popups.first?.isExtensionPage == false)
        #expect(popups.first?.problem == nil)
    }

    @Test("Catches: a popup of a web page that takes the extension status of a shared configuration and so shows an extension page")
    func aPopupOfAWebPageCannotShowAnExtensionPage() async throws {
        let opener = try #require(try tabs[open(server.url("/").absoluteString)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Plain" })

        _ = try await opener.webView.evaluateJavaScript("window.open('\(host.optionsPage(of: id).absoluteString)'); 1")

        #expect(await eventually { popups.first?.problem == "Kelpie opens an extension's pages only from the extension." })
        #expect(popups.first?.isExtensionPage == false)
        #expect(popups.first?.title != "Probe Options")
    }

    @Test("Catches: a web popup that cannot frame a loaded extension's page, as an element picker needs")
    func aWebPopupMayFrameALoadedExtensionPage() async throws {
        let opener = try #require(try tabs[open(server.url("/").absoluteString)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Plain" })

        _ = try await opener.webView.evaluateJavaScript("window.open('\(server.url("/framed").absoluteString)'); 1")

        #expect(await eventually { popups.first?.title == "framed" })
    }

    @Test("Catches: window.open of a web address from an extension page that leaves a blank extension tab beside the opened web tab")
    func aWebAddressFromAnExtensionPageLeavesNoBlankTab() async throws {
        let opener = try #require(try tabs[open(host.optionsPage(of: id).absoluteString)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Probe Options" })

        _ = try await opener.webView.evaluateJavaScript("window.open('\(server.url("/").absoluteString)'); 1")

        #expect(await eventually { !popupOpens.isEmpty || popups.first?.title == "Plain" })
        try await Task.sleep(for: .milliseconds(300))
        let blank = popups.filter { $0.location == BrowserAddress.blank }
        #expect(blank.isEmpty, "a blank tab stays beside the opened page")
    }

    @Test("Catches: a popup of a popup of an extension page that falls back to a web tab and is refused")
    func aPopupOfAPopupOfAnExtensionPageLoadsAnExtensionPage() async throws {
        let options = try host.optionsPage(of: id).absoluteString
        let opener = try #require(try tabs[open(options)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Probe Options" })
        _ = try await opener.webView.evaluateJavaScript("window.open('\(options)'); 1")
        #expect(await eventually { popups.first?.title == "Probe Options" })

        _ = try await popups[0].webView.evaluateJavaScript("window.open('\(options)'); 1")

        #expect(await eventually { popups.count == 2 && popups[1].title == "Probe Options" })
        #expect(popups.last?.problem == nil)
    }

    @Test("Catches: a popup of an extension that stopped meanwhile that loads its page or stays silent")
    func aPopupOfAnExtensionThatStoppedSaysSo() async throws {
        let options = try host.optionsPage(of: id).absoluteString
        let opener = try #require(try tabs[open(options)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Probe Options" })
        try await host.setEnabled(id, false)

        _ = try await opener.webView.evaluateJavaScript("window.open('\(options)'); 1")

        try await Task.sleep(for: .milliseconds(500))
        let popup = popups.first
        #expect(popup == nil || popup?.problem != nil, "a popup of a stopped extension loaded or stayed blank without a word")
    }

    @Test("Catches: an extension page that opens about:blank and then sends it to its own page, where the popup is refused and left blank")
    func aBlankPopupOfAnExtensionPageCanThenShowAnExtensionPage() async throws {
        let options = try host.optionsPage(of: id).absoluteString
        let opener = try #require(try tabs[open(options)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Probe Options" })

        _ = try await opener.webView.evaluateJavaScript("var w = window.open('about:blank'); w.location = '\(options)'; 1")

        #expect(await eventually { popups.first?.title == "Probe Options" })
        #expect(popups.first?.problem == nil)
    }

    @Test("Catches: a script of an extension page that writes into its about:blank popup loses the popup or opens a web tab")
    func anExtensionPageCanWriteIntoABlankPopup() async throws {
        let opener = try #require(try tabs[open(host.optionsPage(of: id).absoluteString)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Probe Options" })

        let text = try await opener.webView.evaluateJavaScript(
            "var w = window.open('about:blank'); w.document.write('<p>hello</p>'); w.document.close(); w.document.body.innerText",
        )

        #expect(text as? String == "hello")
        #expect(popupOpens.isEmpty)
        #expect(popups.count == 1)
    }

    @Test("Catches: a web address with an upper-case scheme from an extension page that leaves a blank extension tab")
    func anUpperCaseWebAddressFromAnExtensionPageLeavesNoBlankTab() async throws {
        let opener = try #require(try tabs[open(host.optionsPage(of: id).absoluteString)])
        collectPopups(of: opener)
        #expect(await eventually { opener.title == "Probe Options" })
        let address = server.url("/").absoluteString.replacingOccurrences(of: "http://", with: "HTTP://")

        _ = try await opener.webView.evaluateJavaScript("window.open('\(address)'); 1")

        #expect(await eventually { !popupOpens.isEmpty || !popups.isEmpty })
        try await Task.sleep(for: .milliseconds(300))
        #expect(popups.isEmpty, "a popup was built for a web address")
        #expect(popupOpens.count == 1)
    }
}
