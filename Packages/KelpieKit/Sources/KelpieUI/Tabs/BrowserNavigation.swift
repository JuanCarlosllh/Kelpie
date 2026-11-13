import AppKit
import KelpieCore
import WebKit

/// The navigation rules of a browser tab: pages load in place, mail and phone links a user clicks open with the system,
/// web links in an extension's page open a web tab, and anything else, downloads and HTTP sign-in are refused with a note.
@MainActor
final class BrowserNavigation: NSObject, WKNavigationDelegate {
    static let inPlace: Set<String> = ["http", "https", "about", "blob", "data"]
    static let external: Set<String> = ["mailto", "tel"]

    weak var content: BrowserContent?
    var openExternally: (URL) -> Void = { NSWorkspace.shared.open($0) }

    func webView(_: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return .cancel }
        if action.shouldPerformDownload {
            content?.refuse("Kelpie does not download files.")
            return .cancel
        }
        if scheme == ExtensionPage.scheme { return extensionPage(url, for: action) }
        let isMainFrame = action.targetFrame?.isMainFrame != false
        if content?.isExtensionPage == true, isMainFrame, ["http", "https"].contains(scheme), let open = content?.onOpen {
            open(url)
            return .cancel
        }
        let newTab = Self.opensNewTab(type: action.navigationType, modifiers: action.modifierFlags, button: action.buttonNumber)
        if newTab, ["http", "https"].contains(scheme), let open = content?.onOpen {
            open(url)
            return .cancel
        }
        if Self.inPlace.contains(scheme) || content?.localPage(url) != nil { return .allow }
        if Self.external.contains(scheme), action.navigationType == .linkActivated {
            openExternally(url)
        } else {
            content?.refuse("Kelpie does not open \(scheme) links.")
        }
        return .cancel
    }

    /// A web page may frame a loaded extension's page, as uBlock's element picker does, but never show one as its own page.
    private func extensionPage(_ url: URL, for action: WKNavigationAction) -> WKNavigationActionPolicy {
        guard let content, let id = ExtensionPage.id(of: url), content.isLoadedExtension(id) else {
            if action.targetFrame?.isMainFrame != false { content?.refuse("Kelpie does not run that extension, so its page cannot open.") }
            return .cancel
        }
        if content.isExtensionPage || action.targetFrame?.isMainFrame == false { return .allow }
        content.refuse("Kelpie opens an extension's pages only from the extension.")
        return .cancel
    }

    /// ⌘-click and middle click on a link open a tab, as in Safari. WebKit numbers buttons as NSEvent does, so 2 is the middle one.
    static func opensNewTab(type: WKNavigationType, modifiers: NSEvent.ModifierFlags, button: Int) -> Bool {
        type == .linkActivated && (modifiers.contains(.command) || button == 2)
    }

    func webView(_: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let disposition = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition") ?? ""
        guard response.canShowMIMEType, !disposition.lowercased().hasPrefix("attachment") else {
            if response.isForMainFrame { content?.refuse("Kelpie does not download files.") }
            return .cancel
        }
        return .allow
    }

    func webView(_: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        switch challenge.protectionSpace.authenticationMethod {
        case NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM:
            content?.refuse("Kelpie does not sign in with HTTP authentication.")
            return (.cancelAuthenticationChallenge, nil)
        default:
            return (.performDefaultHandling, nil)
        }
    }

    func webView(_: WKWebView, didCommit _: WKNavigation!) {
        content?.committed()
    }

    func webView(_: WKWebView, didFinish _: WKNavigation!) {
        content?.finished()
    }

    func webView(_: WKWebView, didFail _: WKNavigation!, withError error: any Error) {
        content?.fail(error)
    }

    func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError error: any Error) {
        content?.fail(error)
    }

    func webViewWebContentProcessDidTerminate(_: WKWebView) {
        content?.crashed()
    }
}
