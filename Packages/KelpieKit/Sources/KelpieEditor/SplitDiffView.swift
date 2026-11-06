import AppKit
import KelpieCore

/// The old file's lines on the left and the new file's on the right, row for row. Scrolling follows by row,
/// because each side may still estimate where rows it has not laid out sit.
@MainActor
public final class SplitDiffView: NSView, ReviewSurface {
    let old: DiffView
    let new: DiffView
    private let alignment: RowAlignment
    private let separator = NSBox()
    private var shown: (documents: DiffDocuments, files: [FileDiff])?
    private var isFollowing = false
    private var sideWidth = 0.0
    private var settling: Task<Void, Never>?

    public var onTopFileChange: ((Int?) -> Void)?
    public var onShowFile: ((Int) -> Void)?

    public init() {
        let old = DiffView(side: .old)
        let new = DiffView(side: .new)
        self.old = old
        self.new = new
        alignment = RowAlignment(old: old, new: new)
        super.init(frame: .zero)
        separator.boxType = .separator
        addSubview(old)
        addSubview(separator)
        addSubview(new)
        new.onTopFileChange = { [weak self] in self?.onTopFileChange?($0) }
        for side in [old, new] {
            side.onShowFile = { [weak self] in self?.onShowFile?($0) }
            NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: side.contentView)
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    public var textView: NSTextView {
        new.textView
    }

    public var topFile: Int? {
        new.topFile
    }

    /// Both sides sit at one row, so the old number comes from the old side and the rest from the new.
    public var anchor: DiffAnchor? {
        guard let anchor = new.anchor, let index = new.firstVisibleIndex, old.document.rows.indices.contains(index) else { return new.anchor }
        return DiffAnchor(path: anchor.path, oldNumber: old.document.rows[index].oldNumber, newNumber: anchor.newNumber, later: anchor.later)
    }

    public func show(_ documents: DiffDocuments, files: [FileDiff]) {
        guard shown?.documents != documents || shown?.files != files else { return }
        let anchor = anchor
        shown = (documents, files)
        stopSettling()
        isFollowing = true
        old.load(documents.old, files: files.map { $0.keeping(.old) })
        new.load(documents.new, files: files.map { $0.keeping(.new) })
        alignment.reload()
        isFollowing = false
        scroll(to: anchor)
        for side in [old, new] {
            side.updateTopFile()
            side.colour()
        }
    }

    public func scroll(toFile index: Int) {
        lead { new.scroll(toFile: index) }
    }

    public func scroll(to anchor: DiffAnchor) {
        scroll(to: Optional(anchor))
    }

    public func end() {
        old.end()
        new.end()
    }

    /// Both sides take the style and their new gutter width before either lays out, so the rows level against the new metrics.
    public func apply(_ style: EditorStyle) {
        let anchor = anchor
        let relayout = style.relayouts(from: new.style)
        stopSettling()
        isFollowing = true
        old.restyle(style)
        new.restyle(style)
        old.layoutSubtreeIfNeeded()
        new.layoutSubtreeIfNeeded()
        alignment.reload()
        if relayout {
            old.layOutInOrder()
            new.layOutInOrder()
        }
        isFollowing = false
        scroll(to: anchor)
    }

    override public func layout() {
        super.layout()
        let half = ((bounds.width - 1) / 2).rounded(.down)
        let top = half == sideWidth ? nil : new.topRow
        lead {
            old.frame = NSRect(x: 0, y: 0, width: half, height: bounds.height)
            separator.frame = NSRect(x: half, y: 0, width: 1, height: bounds.height)
            new.frame = NSRect(x: half + 1, y: 0, width: bounds.width - half - 1, height: bounds.height)
            guard half != sideWidth else { return }
            sideWidth = half
            old.layoutSubtreeIfNeeded()
            new.layoutSubtreeIfNeeded()
            alignment.reset()
            guard let top else { return }
            settleSoon()
            new.scroll(toRow: top.row, offset: top.offset, exact: false)
        }
    }

    /// A drag changes the width many times a second, so each step lays out only the top row, and both sides lay out
    /// through it once the width rests. Until then TextKit estimates where the rows above sit.
    private func settleSoon() {
        settling?.cancel()
        settling = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, let self, let top = new.topRow else { return }
            settling = nil
            lead { new.scroll(toRow: top.row, offset: top.offset) }
        }
    }

    private func stopSettling() {
        settling?.cancel()
        settling = nil
    }

    /// Tests wait here until both sides are laid out through the top row after a resize.
    func resizeSettled() async {
        while let task = settling {
            await task.value
            if settling == task { return }
        }
    }

    /// Tests wait here until both sides show their colours.
    func coloursSettled() async {
        await old.coloursSettled()
        await new.coloursSettled()
    }

    /// An old number finds its row on the old side, any other on the new. Both sides hold the same rows.
    private func scroll(to anchor: DiffAnchor?) {
        let index = anchor.flatMap { ($0.oldNumber == nil ? new : old).index(matching: $0) } ?? 0
        lead { new.scroll(toRow: index) }
        new.updateTopFile()
    }

    /// TextKit resizes and scrolls the new side on its own while it lays out, so the old side follows only where it ends.
    private func lead(_ move: () -> Void) {
        isFollowing = true
        move()
        isFollowing = false
        follow(new)
    }

    @objc private func scrolled(_ notification: Notification) {
        guard let clip = notification.object as? NSClipView else { return }
        follow(clip === old.contentView ? old : new)
    }

    /// Both sides reach as far sideways as the longer one, so a side never stops short and pulls the other back.
    private func follow(_ leader: DiffView) {
        let follower = leader === old ? new : old
        guard !isFollowing, leader.document.rows.count == follower.document.rows.count, let top = leader.topRow else { return }
        isFollowing = true
        let reach = max(old.reach, new.reach)
        old.sharedReach = reach
        new.sharedReach = reach
        follower.scroll(toRow: top.row, offset: top.offset, exact: settling == nil, sideways: leader.sidewaysOffset)
        isFollowing = false
    }
}

private extension FileDiff {
    /// Each side highlights only its own file.
    func keeping(_ side: DiffSide) -> FileDiff {
        FileDiff(change: change, body: body, oldText: side == .old ? oldText : nil, newText: side == .new ? newText : nil)
    }
}
