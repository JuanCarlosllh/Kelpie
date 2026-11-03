import AppKit
import KelpieCore
import KelpieEditor

struct MarkdownKind: DocumentKind {
    let kind = TabKind.markdown
    let watcher: any FolderWatching
    let widths: MarkdownWidths

    func exists(_ location: String) -> Bool {
        File.exists(location)
    }

    /// The first read fails the open early, as a file tab does. The content reads again once it watches.
    func open(_ location: String, lookChanged: @escaping () -> Void) throws -> any TabContent {
        let content = try MarkdownContent(path: location, first: TextFile.read(location), watcher: watcher, lookChanged: lookChanged)
        widths.join(content)
        return content
    }
}

/// A markdown file as it is on disk, never as an editor holds it. Each change renders it again off the main thread.
/// One read runs at a time with at most one more queued, and a failed read keeps what is on screen and says why.
@MainActor
final class MarkdownContent: TabContent {
    private static let settle: Duration = .milliseconds(200)

    private enum Loaded {
        case same
        case changed(String, MarkdownRendering)
        case failed(TextFileError)
    }

    let path: String
    private let lookChanged: () -> Void
    private let reader = MarkdownView()
    private let page: MarkdownPage
    private var watch: (any FolderWatch)?
    private var source: String
    private var rendered = false
    private var settling: Task<Void, Never>?
    private var reading: Task<Void, Never>?
    private var queued = false
    private var pendingHeading: String??
    private(set) var links: Set<URL> = []
    private(set) var note: String?
    private(set) var canEdit = true
    private(set) var width = MarkdownWidth.medium
    private var tab: TabID?
    private var run: ((CommandDescriptor, [String: String]) -> Void)?

    init(path: String, first: TextFile, watcher: any FolderWatching, lookChanged: @escaping () -> Void) {
        self.path = path
        self.lookChanged = lookChanged
        source = first.text
        page = MarkdownPage(body: reader)
        reader.onLink = { [weak self] url in self?.follow(url) }
        watch = watcher.watch([(path as NSString).deletingLastPathComponent]) { [path, weak self] paths in
            guard paths?.contains(path) ?? true else { return }
            Task { @MainActor in self?.changed() }
        }
        refreshPage()
        load()
    }

    var view: NSView {
        page
    }

    var focusTarget: NSView {
        reader.textView
    }

    var look: TabLook {
        TabLook(title: (path as NSString).lastPathComponent)
    }

    var topHeading: String? {
        reader.topHeading
    }

    func text() throws(TerminalError) -> String {
        source
    }

    func end() {
        watch?.stop()
        watch = nil
        settling?.cancel()
        reading?.cancel()
        reader.end()
    }

    func attach(as id: TabID, run: @escaping (CommandDescriptor, [String: String]) -> Void) {
        tab = id
        self.run = run
    }

    /// Before the first render the heading waits for it.
    func scroll(to heading: String?) {
        guard rendered else { return pendingHeading = .some(heading) }
        reader.scroll(toHeading: heading)
    }

    func show(_ width: MarkdownWidth) {
        self.width = width
        reader.width = width
        refreshPage()
    }

    /// One setting holds the width of every reader, so the menu changes it rather than this column alone.
    func choose(_ width: MarkdownWidth) {
        run?(.setSetting, ["key": SettingDescriptor.markdownWidth.key.rawValue, "value": width.rawValue])
    }

    private func changed() {
        guard watch != nil, settling == nil else { return }
        settling = Task { [weak self] in
            try? await Task.sleep(for: Self.settle)
            guard let self, !Task.isCancelled else { return }
            settling = nil
            load()
        }
    }

    private func load() {
        guard reading == nil else { return queued = true }
        let current = rendered ? source : nil
        let path = path
        reading = Task { [weak self] in
            let loaded = await Self.read(path, unless: current)
            guard let self, !Task.isCancelled else { return }
            reading = nil
            apply(loaded)
            if queued {
                queued = false
                load()
            }
        }
    }

    @concurrent private nonisolated static func read(_ path: String, unless current: String?) async -> sending Loaded {
        do throws(TextFileError) {
            let text = try TextFile.read(path).text
            guard text != current else { return .same }
            return await .changed(text, MarkdownText.render(text, path: path))
        } catch {
            return .failed(error)
        }
    }

    private func apply(_ loaded: Loaded) {
        switch loaded {
        case .same:
            canEdit = true
            note = Self.emptiness(of: source)
        case let .changed(text, rendering):
            source = text
            links = rendering.links
            canEdit = true
            note = Self.emptiness(of: text)
            reader.show(rendering)
            if !rendered, let heading = pendingHeading { reader.scroll(toHeading: heading) }
            rendered = true
            pendingHeading = nil
        case let .failed(error):
            canEdit = error != .missing
            note = error == .missing ? "The file was deleted." : "Not current: \(error)."
        }
        refreshPage()
        lookChanged()
    }

    private static func emptiness(of text: String) -> String? {
        text.allSatisfy(\.isWhitespace) ? "This file is empty." : nil
    }

    private func refreshPage() {
        page.show(MarkdownHeader(
            path: path, note: note, canEdit: canEdit, width: width,
            choose: { [weak self] in self?.choose($0) }, edit: { [weak self] in self?.edit() },
        ))
    }

    private func edit() {
        run?(.openFile, ["path": path])
    }

    private func follow(_ url: URL) {
        guard let run, let tab else { return }
        run(.followMarkdownLink, ["terminal": String(tab.rawValue), "link": url.absoluteString])
    }
}
