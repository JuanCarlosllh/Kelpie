import AppKit
import KelpieCore
import KelpieEditor
import SwiftUI

struct DiffKind: DocumentKind {
    let kind = TabKind.diff
    let changes: any ChangeReading

    /// A deleted file still has a diff, so only its folder must remain.
    func exists(_ location: String) -> Bool {
        DiffTarget.parse(location).map { Folder.exists($0.target.root) } ?? false
    }

    func open(_ location: String, lookChanged: @escaping () -> Void) throws -> any TabContent {
        guard let (target, file) = DiffTarget.parse(location) else { throw CommandError.invalidArguments("\(location) is not a diff") }
        return DiffContent(target: target, file: file, changes: changes, lookChanged: lookChanged)
    }
}

enum DiffAction {
    case previous, next, keep, openFile
    case layout(DiffLayout)
}

/// Every file of one scope, one after another. Reads coalesce: one in flight and at most one more queued.
@MainActor
final class DiffContent: TabContent {
    private typealias Loaded = Result<(review: ScopeReview, documents: DiffDocuments), ChangeError>

    private let changes: any ChangeReading
    private let lookChanged: () -> Void
    private let page = DiffPage()
    private(set) var target: DiffTarget
    private(set) var review: ScopeReview?
    /// Why there is no review to show.
    private(set) var message: String?
    /// Why the review on screen is not the latest.
    private(set) var problem: String?
    private(set) var surface: (any ReviewSurface)?
    private(set) var layout = DiffLayout.unified
    private(set) var style = EditorStyle()
    private(set) var options = DiffOptions()
    /// Whether the read in flight has taken its options, so options set before it starts need no second read.
    private var hasTakenOptions = false
    private var documents: DiffDocuments?
    private var loading: Task<Void, Never>?
    private var generation = 0
    private var queued = false
    private var pendingScroll: String??
    /// Previous and Next count from the file they last scrolled to, while the screen has not moved since.
    private var commanded: (file: Int, top: Int?)?
    /// Files the user asked to see although the review left them out.
    private var shown: Set<String> = []
    private var tab: TabID?
    private var run: ((CommandDescriptor, [String: String]) -> Void)?

    init(target: DiffTarget, file: String?, changes: any ChangeReading, lookChanged: @escaping () -> Void) {
        self.target = target
        self.changes = changes
        self.lookChanged = lookChanged
        pendingScroll = .some(file)
        refreshPage()
        load()
    }

    var view: NSView {
        page
    }

    var focusTarget: NSView {
        surface?.textView ?? page
    }

    var look: TabLook {
        guard let review else { return TabLook(title: scopeLabel) }
        return TabLook(title: "\(scopeLabel) · \(Self.count(review.files.count + review.more))")
    }

    var paths: [String] {
        review?.files.map(\.change.path) ?? []
    }

    var topFile: String? {
        surface?.topFile.flatMap { paths.indices.contains($0) ? paths[$0] : nil }
    }

    func end() {
        loading?.cancel()
        surface?.end()
    }

    func attach(as id: TabID, run: @escaping (CommandDescriptor, [String: String]) -> Void) {
        tab = id
        self.run = run
    }

    /// The preview shows another review from the top.
    func retarget(_ target: DiffTarget, file: String?) {
        self.target = target
        loading?.cancel()
        loading = nil
        queued = false
        review = nil
        message = nil
        problem = nil
        shown = []
        commanded = nil
        surface?.end()
        surface = nil
        documents = nil
        pendingScroll = .some(file)
        refreshPage()
        load()
        lookChanged()
    }

    /// A missing file opens the review at its top. A rename is found by either path.
    func scroll(to file: String?) {
        guard let review, let view = surface else {
            pendingScroll = .some(file)
            return
        }
        let index = file.flatMap { file in review.files.firstIndex { $0.change.path == file || $0.change.previousPath == file } } ?? 0
        commanded = nil
        if view.topFile != index { view.scroll(toFile: index) }
    }

    /// From the file last commanded while the screen stayed there, so a short last file cannot trap Next.
    func step(by offset: Int) {
        guard let view = surface, let count = review?.files.count, count > 0 else { return }
        let base = commanded.flatMap { $0.top == view.topFile ? $0.file : nil } ?? view.topFile ?? 0
        guard (0 ..< count).contains(base + offset) else { return }
        view.scroll(toFile: base + offset)
        commanded = (base + offset, view.topFile)
    }

    func reload() {
        load()
    }

    /// Swaps the review on screen for the other layout at the same line. The keys move with it.
    func show(_ layout: DiffLayout) {
        guard layout != self.layout else { return }
        self.layout = layout
        commanded = nil
        guard let previous = surface, let review, let documents else { return refreshPage() }
        let anchor = previous.anchor
        let hadKeys = previous.window.map { $0.firstResponder === previous.textView } ?? false
        previous.end()
        let next = makeSurface()
        surface = next
        refreshPage()
        page.layoutSubtreeIfNeeded()
        next.show(documents, files: review.files)
        if let anchor { next.scroll(to: anchor) }
        if hadKeys { page.window?.makeFirstResponder(next.textView) }
        refreshPage()
    }

    /// Tests wait here until no read is in flight or queued.
    func loaded() async {
        while let task = loading {
            await task.value
            if loading == task { return }
        }
    }

    private func load() {
        guard loading == nil else {
            queued = true
            return
        }
        generation += 1
        let generation = generation
        let target = target
        let shown = shown
        let changes = changes
        hasTakenOptions = false
        loading = Task { [weak self] in
            guard let options = self?.options else { return }
            self?.hasTakenOptions = true
            let loaded = await Self.read(target, shown: shown, changes: changes, options: options)
            guard let self, self.generation == generation else { return }
            loading = nil
            apply(loaded)
            if queued {
                queued = false
                load()
            }
        }
    }

    /// Off the main thread: the review, any file the user asked to see, and the document built from them.
    @concurrent
    private nonisolated static func read(_ target: DiffTarget, shown: Set<String>, changes: any ChangeReading, options: DiffOptions) async -> Loaded {
        do throws(ChangeError) {
            let review = try await changes.review(of: target, options: options)
            var files = review.files
            for (index, file) in files.enumerated() where file.body == .leftOut && shown.contains(file.change.path) {
                if let alone = try? await changes.diff(of: file.change.path, in: target, options: options) { files[index] = alone }
            }
            return .success((ScopeReview(files: files, more: review.more), DiffDocuments(files: files, more: review.more)))
        } catch {
            return .failure(error)
        }
    }

    private func apply(_ loaded: Loaded) {
        switch loaded {
        case let .success((review, documents)):
            self.review = review
            self.documents = documents
            problem = nil
            if review.files.isEmpty {
                message = "No changes in this scope."
                surface?.end()
                surface = nil
            } else {
                message = nil
                let view = surface ?? makeSurface()
                surface = view
                refreshPage()
                page.layoutSubtreeIfNeeded()
                view.show(documents, files: review.files)
                if let file = pendingScroll {
                    pendingScroll = nil
                    scroll(to: file)
                }
            }
        case let .failure(error):
            if review == nil { message = Self.message(for: error) } else { problem = "Not current: \(error)" }
        }
        refreshPage()
        lookChanged()
    }

    private func makeSurface() -> any ReviewSurface {
        let surface: any ReviewSurface = layout == .split ? SplitDiffView() : DiffView()
        surface.apply(style)
        surface.onTopFileChange = { [weak self] _ in self?.refreshPage() }
        surface.onShowFile = { [weak self] index in self?.showFile(at: index) }
        return surface
    }

    private func showFile(at index: Int) {
        guard paths.indices.contains(index) else { return }
        shown.insert(paths[index])
        load()
    }

    var header: DiffHeader {
        let files = review?.files ?? []
        return DiffHeader(
            scope: scopeLabel,
            summary: review.map { review in
                "\(Self.count(review.files.count + review.more))  +\(Self.total(\.additions, of: files)) −\(Self.total(\.deletions, of: files))"
            },
            problem: problem,
            canStep: !files.isEmpty,
            isSplit: layout == .split,
        ) { [weak self] in self?.act($0) }
    }

    private func refreshPage() {
        let files = review?.files ?? []
        let top = surface?.topFile.flatMap { files.indices.contains($0) ? files[$0] : nil }
        let bar = top.map { file in
            FileBar(path: file.change.path, canOpen: file.change.status != .deleted) { [weak self] in self?.act(.openFile) }
        }
        page.show(header: header, bar: bar, body: surface, message: message)
    }

    func act(_ action: DiffAction) {
        guard let run, let tab else { return }
        let arguments = ["terminal": String(tab.rawValue)]
        switch action {
        case .previous: run(.previousDiff, arguments)
        case .next: run(.nextDiff, arguments)
        case .keep: run(.keepDiff, arguments)
        case .openFile:
            guard let file = topFile else { return }
            run(.openFile, ["path": (target.root as NSString).appendingPathComponent(file)])
        case let .layout(layout):
            run(.setSetting, ["key": SettingDescriptor.diffLayout.key.rawValue, "value": layout.rawValue])
        }
    }

    private var scopeLabel: String {
        switch target.scope {
        case .uncommitted: "uncommitted"
        case .branch: "branch"
        case let .commit(hash): String(hash.prefix(7))
        }
    }

    private static func count(_ files: Int) -> String {
        files == 1 ? "1 file" : "\(files) files"
    }

    private static func total(_ count: KeyPath<FileChange, Int?>, of files: [FileDiff]) -> Int {
        files.reduce(0) { $0 + ($1.change[keyPath: count] ?? 0) }
    }

    private static func message(for error: ChangeError) -> String {
        switch error {
        case .notOnBranch: "This commit is no longer on the branch."
        case .notRepository: "The folder is gone or is not a git repository."
        case .noCommits: "The repository has no commits yet."
        case .timedOut, .failed: "The review could not be read: \(error)."
        }
    }
}

extension DiffContent {
    func apply(_ style: EditorStyle) {
        self.style = style
        surface?.apply(style)
    }

    /// The window sets options right after a review opens, before its first read starts, which then takes them.
    func apply(_ options: DiffOptions) {
        guard options != self.options else { return }
        self.options = options
        if loading == nil || hasTakenOptions { load() }
    }

    /// A patch of every file with hunks, which `git apply` takes.
    func text() throws(TerminalError) -> String {
        (review?.files ?? []).compactMap { file -> String? in
            let shown: [Hunk]? = if case let .hunks(hunks) = file.body { hunks } else { nil }
            guard let hunks = file.patchHunks ?? shown else { return nil }
            let change = file.change
            let old = change.status == .added || change.status == .untracked ? "/dev/null" : "a/\(change.previousPath ?? change.path)"
            let new = change.status == .deleted ? "/dev/null" : "b/\(change.path)"
            return "--- \(old)\n+++ \(new)\n" + hunks.map(Self.patch).joined()
        }.joined()
    }

    private static func patch(_ hunk: Hunk) -> String {
        let range = "@@ -\(hunk.oldStart),\(hunk.oldCount) +\(hunk.newStart),\(hunk.newCount) @@"
        let header = hunk.context.isEmpty ? range : "\(range) \(hunk.context)"
        let lines = hunk.lines.map { line in
            switch line.kind {
            case .added: "+\(line.text)"
            case .removed: "-\(line.text)"
            case .context: " \(line.text)"
            }
        }
        return ([header] + lines).map { $0 + "\n" }.joined()
    }
}
