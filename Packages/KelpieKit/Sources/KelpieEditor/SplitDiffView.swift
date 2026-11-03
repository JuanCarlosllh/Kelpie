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
        isFollowing = true
        old.show(documents.old, files: files.map { $0.keeping(.old) })
        new.show(documents.new, files: files.map { $0.keeping(.new) })
        alignment.reset()
        isFollowing = false
        scroll(to: anchor)
    }

    public func scroll(toFile index: Int) {
        new.scroll(toFile: index)
        follow(new)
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
        isFollowing = true
        old.restyle(style)
        new.restyle(style)
        old.layoutSubtreeIfNeeded()
        new.layoutSubtreeIfNeeded()
        alignment.reset()
        old.layOutInOrder()
        new.layOutInOrder()
        isFollowing = false
        scroll(to: anchor)
    }

    override public func layout() {
        super.layout()
        let half = ((bounds.width - 1) / 2).rounded(.down)
        old.frame = NSRect(x: 0, y: 0, width: half, height: bounds.height)
        separator.frame = NSRect(x: half, y: 0, width: 1, height: bounds.height)
        new.frame = NSRect(x: half + 1, y: 0, width: bounds.width - half - 1, height: bounds.height)
        guard half != sideWidth else { return }
        sideWidth = half
        let top = new.topRow
        old.layoutSubtreeIfNeeded()
        new.layoutSubtreeIfNeeded()
        alignment.reset()
        guard let top else { return }
        new.scroll(toRow: top.row, offset: top.offset)
        follow(new)
    }

    /// Tests wait here until both sides show their colours.
    func coloursSettled() async {
        await old.coloursSettled()
        await new.coloursSettled()
    }

    /// An old number finds its row on the old side, any other on the new. Both sides hold the same rows.
    private func scroll(to anchor: DiffAnchor?) {
        let index = anchor.flatMap { ($0.oldNumber == nil ? new : old).index(matching: $0) } ?? 0
        new.scroll(toRow: index)
        new.updateTopFile()
        follow(new)
    }

    @objc private func scrolled(_ notification: Notification) {
        guard let clip = notification.object as? NSClipView else { return }
        follow(clip === old.contentView ? old : new)
    }

    private func follow(_ leader: DiffView) {
        let follower = leader === old ? new : old
        guard !isFollowing, leader.document.rows.count == follower.document.rows.count, let top = leader.topRow else { return }
        isFollowing = true
        follower.scroll(toRow: top.row, offset: top.offset)
        isFollowing = false
    }
}

private extension FileDiff {
    /// Each side highlights only its own file.
    func keeping(_ side: DiffSide) -> FileDiff {
        FileDiff(change: change, body: body, oldText: side == .old ? oldText : nil, newText: side == .new ? newText : nil)
    }
}
