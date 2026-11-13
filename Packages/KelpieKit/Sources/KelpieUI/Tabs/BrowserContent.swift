import AppKit
import KelpieCore
import WebKit

struct BrowserKind: DocumentKind {
    let kind = TabKind.browser
    let store: WKWebsiteDataStore
    var host: ExtensionHost?

    /// A web page needs no file, so it always comes back. An extension's page comes back while the extension is installed and on,
    /// read from the saved list, because tabs restore before the extensions load.
    func exists(_ location: String) -> Bool {
        if let file = URL(string: location), file.isFileURL { return File.exists(file.path(percentEncoded: false)) }
        guard let id = URL(string: location).flatMap(ExtensionPage.id(of:)) else { return true }
        return host?.isEnabled(id) == true
    }

    func open(_ location: String, lookChanged: @escaping () -> Void) throws -> any TabContent {
        try content(at: location, lookChanged: lookChanged)
    }

    /// An extension's page runs in a view built from its context, because WebKit cancels extension URLs in any other view.
    /// A file shows only with `folder`, the folder of its space, and only when it lies inside it.
    func content(at location: String, folder: String? = nil, lookChanged: @escaping () -> Void) throws -> BrowserContent {
        if let file = URL(string: location), file.isFileURL {
            guard let folder, LocalPage(url: file, folder: folder) != nil else {
                throw CommandError.invalidArguments("a browser tab shows a file only from the folder of its space")
            }
            let configuration = BrowserContent.configuration(store: store, extensions: host?.controller)
            return wire(BrowserContent(location: location, configuration: configuration, folder: folder, lookChanged: lookChanged))
        }
        guard let page = URL(string: location), ExtensionPage.id(of: page) != nil else {
            let content = BrowserContent(
                location: location, configuration: BrowserContent.configuration(store: store, extensions: host?.controller), lookChanged: lookChanged,
            )
            return wire(content)
        }
        guard let host, let configuration = host.configuration(forPage: page) else { throw ExtensionHostError.notLoaded }
        return wire(BrowserContent(location: location, configuration: configuration, lookChanged: lookChanged))
    }

    /// A popup keeps WebKit's configuration and so its opener, and a popup of an extension page is a page of that extension.
    func popup(_ configuration: WKWebViewConfiguration, openedBy opener: BrowserContent, lookChanged: @escaping () -> Void) -> BrowserContent {
        wire(BrowserContent(location: BrowserAddress.blank, configuration: configuration, extensionPage: opener.isExtensionPage, lookChanged: lookChanged))
    }

    private func wire(_ content: BrowserContent) -> BrowserContent {
        guard let host else { return content }
        content.isLoadedExtension = host.isLoaded
        guard !content.isExtensionPage else { return content }
        content.isInstalledExtension = { [weak host] id in host?.installed.extensions.contains { $0.id == id } == true }
        content.extensionButtons = { [weak host, weak content] in host?.buttons(for: content?.tab) ?? [] }
        return content
    }
}

/// A web page in a `WKWebView`. It loads when it first shows, so restored tabs start no web process until the user sees them.
@MainActor
final class BrowserContent: TabContent {
    /// WebKit's code for a navigation that a policy decision stopped, which this tab reports itself.
    static let frameLoadInterrupted = 102

    enum Inspector: String {
        case hidden, docked, window, unavailable
    }

    let webView: WKWebView
    let page: BrowserPage
    private let dock: InspectorDock
    private let lookChanged: () -> Void
    let navigation = BrowserNavigation()
    private let pageUI = BrowserUI()
    var onPopup: ((WKWebViewConfiguration) -> WKWebView?)?
    var onClose: (() -> Void)?
    var onOpen: ((URL) -> Void)?
    var onLocation: ((String) -> Void)?
    private var reportedLocation: String?
    private var observations: [NSKeyValueObservation] = []
    private var pending: URL?
    private(set) var problem: String?
    private(set) var pageText = ""
    private(set) var tab: TabID?
    let addressField = BrowserContent.makeAddressField()
    private let addressKeys = AddressFieldKeys()
    var run: ((CommandDescriptor, [String: String]) -> Void)?
    /// Only a loaded extension's pages may load in a frame, and only an extension tab may show one as its page.
    var isLoadedExtension: (String) -> Bool = { _ in false }
    var isInstalledExtension: (String) -> Bool = { _ in false }
    var extensionButtons: () -> [BrowserHeader.Extension] = { [] }
    /// The window shows the install sheet: for a store id from Add to Kelpie, or a panel for a file.
    var onInstall: ((String?) -> Void)?
    var shownHeader = BrowserHeader.State()
    let isExtensionPage: Bool
    /// The folder of the space that a tab opened from the Files section may read. Web tabs have none.
    let folder: String?

    init(
        location: String, configuration: WKWebViewConfiguration, extensionPage: Bool = false, folder: String? = nil, lookChanged: @escaping () -> Void,
    ) {
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isInspectable = true
        webView.allowsBackForwardNavigationGestures = true
        dock = InspectorDock(webView: webView)
        page = BrowserPage(body: dock)
        self.lookChanged = lookChanged
        let extensionURL = URL(string: location).flatMap { ExtensionPage.id(of: $0) == nil ? nil : $0 }
        isExtensionPage = extensionURL != nil || extensionPage
        self.folder = folder
        pending = extensionURL ?? URL(string: location).flatMap(localPage)?.url
            ?? BrowserAddress.url(from: location).flatMap { $0.absoluteString == BrowserAddress.blank ? nil : $0 }
        navigation.content = self
        webView.navigationDelegate = navigation
        pageUI.content = self
        webView.uiDelegate = pageUI
        page.onFirstShow = { [weak self] in self?.loadPending() }
        page.onFold = { [weak self] in self?.refreshHeader() }
        addressKeys.submit = { [weak self] in self?.submitAddress() }
        addressKeys.cancel = { [weak self] in self?.cancelAddress() }
        addressField.delegate = addressKeys
        observations = [
            webView.observe(\.url) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed() } },
            webView.observe(\.title) { [weak self] _, _ in MainActor.assumeIsolated { self?.titleChanged() } },
            webView.observe(\.isLoading) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed() } },
            webView.observe(\.canGoBack) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed() } },
            webView.observe(\.canGoForward) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed() } },
        ]
        refreshHeader()
    }

    static func configuration(store: WKWebsiteDataStore, extensions: WKWebExtensionController? = nil) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        configuration.webExtensionController = extensions
        configuration.applicationNameForUserAgent = safariApplicationName
        WebInspector.enableDeveloperExtras(in: configuration.preferences)
        return configuration
    }

    /// Google serves a stub page to WebKit's own user agent, so a tab sends the one the installed Safari sends.
    private static let safariApplicationName: String = {
        let version = Bundle(path: "/Applications/Safari.app")?.infoDictionary?["CFBundleShortVersionString"] as? String
        return "Version/\(version ?? "\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).0") Safari/605.1.15"
    }()

    var view: NSView {
        page
    }

    var focusTarget: NSView {
        webView
    }

    /// The page on screen, or the one waiting for the tab to show.
    var location: String {
        (webView.url ?? pending)?.absoluteString ?? BrowserAddress.blank
    }

    var look: TabLook {
        TabLook(title: title, symbol: "globe")
    }

    var title: String {
        guard let url = webView.url ?? pending, url.absoluteString != BrowserAddress.blank else { return "New Tab" }
        if let title = webView.title, !title.isEmpty { return title }
        return url.isFileURL ? url.lastPathComponent : url.host() ?? url.absoluteString
    }

    var isLoading: Bool {
        webView.isLoading
    }

    var inspector: Inspector {
        let inspector = WebInspector(webView: webView)
        guard inspector.isAvailable else { return .unavailable }
        if dock.dockedInspector != nil { return .docked }
        return inspector.isVisible ? .window : .hidden
    }

    func text() throws(TerminalError) -> String {
        pageText
    }

    func end() {
        pageUI.endSheets()
        WebInspector(webView: webView).close()
        observations.forEach { $0.invalidate() }
        observations = []
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    func attach(as id: TabID, run: @escaping (CommandDescriptor, [String: String]) -> Void) {
        tab = id
        self.run = run
    }

    /// The address waits as `pending` until the page commits, so a first load that fails keeps it for the layout and Reload.
    func load(_ url: URL) {
        pending = url
        problem = nil
        if let page = localPage(url) {
            webView.loadFileURL(page.url, allowingReadAccessTo: URL(filePath: page.folder, directoryHint: .isDirectory))
        } else {
            webView.load(URLRequest(url: url))
        }
        changed()
    }

    func localPage(_ url: URL) -> LocalPage? {
        folder.flatMap { LocalPage(url: url, folder: $0) }
    }

    func back() {
        webView.goBack()
    }

    func forward() {
        webView.goForward()
    }

    func reload() {
        problem = nil
        if webView.url == nil { return loadPending() }
        webView.reload()
        changed()
    }

    func stop() {
        webView.stopLoading()
    }

    /// The store belongs to the checkout, so this empties every browser tab's data, then reloads this page.
    func clearData() async {
        let store = webView.configuration.websiteDataStore
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        reload()
    }

    /// Docks once WebKit shows it, because `show` resets the docked state from WebKit's saved preference.
    func toggleInspector() async {
        let inspector = WebInspector(webView: webView)
        guard inspector.isAvailable else {
            problem = "Open the Web Inspector from Safari > Develop > this Mac > Kelpie."
            return changed()
        }
        if inspector.isVisible {
            inspector.close()
            return changed()
        }
        inspector.show()
        for _ in 0 ..< 100 where !inspector.isVisible {
            try? await Task.sleep(for: .milliseconds(20))
        }
        inspector.attach()
        changed()
    }

    func fail(_ error: any Error) {
        let error = error as NSError
        let cancelled = error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled
        let replaced = error.domain == "WebKitErrorDomain" && error.code == Self.frameLoadInterrupted
        guard !cancelled, !replaced else { return }
        refuse(error.localizedDescription)
    }

    func refuse(_ message: String) {
        problem = message
        changed()
    }

    func committed() {
        pending = nil
        problem = nil
        changed()
    }

    func finished() {
        capture()
        changed()
    }

    func crashed() {
        refuse("The page crashed. Reload to open it again.")
    }

    private func loadPending() {
        guard let url = pending else { return }
        load(url)
    }

    private func changed() {
        if location != reportedLocation {
            reportedLocation = location
            onLocation?(location)
        }
        refreshHeader()
        lookChanged()
    }

    private func titleChanged() {
        capture()
        changed()
    }

    private func capture() {
        Task { [weak self] in
            guard let self, let text = try? await webView.evaluateJavaScript("document.body ? document.body.innerText : ''") as? String else { return }
            pageText = text
        }
    }
}
