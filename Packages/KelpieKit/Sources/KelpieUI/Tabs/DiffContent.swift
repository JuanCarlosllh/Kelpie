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
}

/// A read-only diff of one file of a review, read again on demand and retargeted when it is the preview.
@MainActor
final class DiffContent: TabContent {
    private let changes: any ChangeReading
    private let lookChanged: () -> Void
    private let page = DiffPage()
    private(set) var target: DiffTarget
    private(set) var file: String?
    private(set) var diff: FileDiff?
    private(set) var message: String?
    private(set) var diffView: DiffView?
    private var loading: Task<Void, Never>?
    private var tab: TabID?
    private var run: ((CommandDescriptor, [String: String]) -> Void)?

    init(target: DiffTarget, file: String?, changes: any ChangeReading, lookChanged: @escaping () -> Void) {
        self.target = target
        self.file = file
        self.changes = changes
        self.lookChanged = lookChanged
        load()
    }

    var view: NSView {
        page
    }

    var focusTarget: NSView {
        diffView?.textView ?? page
    }

    var look: TabLook {
        TabLook(title: file.map { "\(($0 as NSString).lastPathComponent) · \(scopeLabel)" } ?? scopeLabel)
    }

    func text() throws(TerminalError) -> String {
        guard case let .hunks(hunks)? = diff?.body else { return message ?? "" }
        return hunks.map(Self.patch).joined()
    }

    func end() {
        loading?.cancel()
        diffView?.end()
    }

    func attach(as id: TabID, run: @escaping (CommandDescriptor, [String: String]) -> Void) {
        tab = id
        self.run = run
    }

    /// Another file of the same review, or nothing for no file.
    func show(file: String?) {
        guard let file, file != self.file else { return }
        retarget(target, file: file)
    }

    /// The preview shows another file from the top.
    func retarget(_ target: DiffTarget, file: String?) {
        self.target = target
        self.file = file
        diff = nil
        diffView?.end()
        diffView = nil
        load()
        lookChanged()
    }

    func reload() {
        load()
    }

    /// Tests wait here until the current target is read.
    func loaded() async {
        await loading?.value
    }

    /// A newer read replaces an older one, whose answer is dropped.
    private func load() {
        loading?.cancel()
        let target = target
        let changes = changes
        message = file == nil ? Self.message(for: .noTextChanges) : nil
        show(nil)
        guard let file else { return }
        loading = Task { [weak self] in
            let result: Result<FileDiff, ChangeError>
            do throws(ChangeError) {
                result = try await .success(changes.diff(of: file, in: target))
            } catch {
                result = .failure(error)
            }
            guard let self, !Task.isCancelled, self.target == target, self.file == file else { return }
            show(result)
        }
    }

    private func show(_ result: Result<FileDiff, ChangeError>?) {
        switch result {
        case let .success(diff) where diff.body.isHunks:
            self.diff = diff
            message = nil
            let view = diffView ?? DiffView()
            diffView = view
            view.show(DiffDocument(files: [diff], more: 0), files: [diff])
        case let .success(diff):
            self.diff = diff
            message = Self.message(for: diff.body)
            diffView = nil
        case let .failure(error):
            diff = nil
            message = Self.message(for: error)
            diffView = nil
        case nil:
            break
        }
        let header = DiffHeader(path: file ?? "", scope: scopeLabel, isDeleted: file == nil || diff?.change.status == .deleted) { [weak self] in self?.act($0) }
        page.show(header: header, body: diffView, message: message)
    }

    private func act(_ action: DiffAction) {
        guard let run, let tab else { return }
        let arguments = ["terminal": String(tab.rawValue)]
        switch action {
        case .previous: run(.previousDiff, arguments)
        case .next: run(.nextDiff, arguments)
        case .keep: run(.keepDiff, arguments)
        case .openFile:
            guard let file else { return }
            run(.openFile, ["path": (target.root as NSString).appendingPathComponent(file)])
        }
    }

    private var scopeLabel: String {
        switch target.scope {
        case .uncommitted: "uncommitted"
        case .branch: "branch"
        case let .commit(hash): String(hash.prefix(7))
        }
    }

    private static func message(for body: DiffBody) -> String {
        switch body {
        case .binary: "Binary file, not shown."
        case .tooLarge: "Larger than 8 MiB, not shown."
        case .notUTF8: "Not UTF-8 text, not shown."
        case .noTextChanges, .hunks: "No changes in this scope."
        case .leftOut: "Not loaded: the review is full."
        }
    }

    private static func message(for error: ChangeError) -> String {
        switch error {
        case .notOnBranch: "This commit is no longer on the branch."
        case .notRepository: "The folder is gone or is not a git repository."
        case .noCommits: "The repository has no commits yet."
        case .timedOut, .failed: "The diff could not be read: \(error)."
        }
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

private extension DiffBody {
    var isHunks: Bool {
        if case .hunks = self { return true }
        return false
    }
}

/// The header bar over the diff, a message, or a spinner while git reads.
private final class DiffPage: NSView {
    private static let headerHeight = 30.0
    private let header = NSHostingView(rootView: AnyView(EmptyView()))
    private var body: NSView?

    init() {
        super.init(frame: .zero)
        header.safeAreaRegions = []
        addSubview(header)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    func show(header view: DiffHeader, body diff: NSView?, message: String?) {
        header.rootView = AnyView(view)
        let next = diff ?? Self.placeholder(message)
        if next !== body {
            body?.removeFromSuperview()
            body = next
            addSubview(next)
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight)
        body?.frame = NSRect(x: 0, y: Self.headerHeight, width: bounds.width, height: max(0, bounds.height - Self.headerHeight))
    }

    private static func placeholder(_ message: String?) -> NSView {
        let view = NSHostingView(rootView: Group {
            if let message {
                ContentUnavailableView(message, systemImage: "plusminus")
            } else {
                ProgressView()
            }
        })
        view.safeAreaRegions = []
        return view
    }
}

private struct DiffHeader: View {
    let path: String
    let scope: String
    let isDeleted: Bool
    let act: (DiffAction) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: path)
                .lineLimit(1)
                .truncationMode(.head)
            Text(verbatim: scope)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Button(CommandDescriptor.previousDiff.title, systemImage: "chevron.up") { act(.previous) }
                .help(CommandDescriptor.previousDiff.title)
            Button(CommandDescriptor.nextDiff.title, systemImage: "chevron.down") { act(.next) }
                .help(CommandDescriptor.nextDiff.title)
            Button(CommandDescriptor.keepDiff.title, systemImage: "pin") { act(.keep) }
                .help(CommandDescriptor.keepDiff.title)
            Button(CommandDescriptor.openFile.title, systemImage: "doc.text") { act(.openFile) }
                .help(CommandDescriptor.openFile.title)
                .disabled(isDeleted)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.callout)
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}
