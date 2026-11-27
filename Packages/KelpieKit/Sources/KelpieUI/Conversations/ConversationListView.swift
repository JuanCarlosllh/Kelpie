import AppKit
import KelpieCore
import SwiftUI

/// Builds only the rows near the screen. A row far away has an estimated height until it is measured,
/// and the row at the top of the screen stays where it is when a height above it changes.
@MainActor
final class ConversationListView: NSView {
    struct Row {
        let entry: ConversationEntry
        let liveIsRunning: Bool?
        /// Composed and laid out on the background queue ahead of the screen: a reply, or a message that AppKit draws.
        let isComposedAhead: Bool
        /// AppKit draws the rows a conversation is mostly made of. SwiftUI draws the rest, which costs more per row.
        let isNative: Bool

        init(entry: ConversationEntry, liveIsRunning: Bool?) {
            self.entry = entry
            self.liveIsRunning = liveIsRunning
            switch entry.item {
            case .reply:
                (isComposedAhead, isNative) = (true, true)
            case .tools:
                (isComposedAhead, isNative) = (false, true)
            case let .user(text, _):
                let message = MessageImages.split(text)
                let drawsNatively = message.images.isEmpty && !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                (isComposedAhead, isNative) = (drawsNatively, drawsNatively)
            case .subagent, .shell, .compacted:
                (isComposedAhead, isNative) = (false, false)
            }
        }
    }

    /// What a new layout keeps in place: the end of the list, or a row and how far the screen's top is below the row's top.
    enum Anchor {
        case end
        case row(String, CGFloat)
        case offset(CGFloat)
    }

    static let spacing: CGFloat = 14
    /// More room above each of the user's messages, so each turn reads as a unit.
    static let turnGap: CGFloat = 12
    static let padding: CGFloat = 16
    static let gutter: CGFloat = 20
    /// Rows this far past the screen are built ahead, and rows three times as far are let go.
    static let reach: CGFloat = 600
    /// A reply this far past the screen keeps its layout, so scrolling to it only has to draw it.
    static let nearby: CGFloat = 4000

    let model: WorkspaceModel
    let tailSource: (session: ConversationSession, place: ConversationPlace)
    let scrollView = NSScrollView()
    let document = FlippedView()
    let expansion = RowExpansion()
    let replies = ReplyLayouts()
    var entries: [ConversationEntry] = []
    var live: [String: Bool] = [:]
    var context = ReplyContext()
    var rows: [Row] = []
    /// A row far from the screen keeps an estimate here until it is measured.
    var heights: [CGFloat] = []
    /// The rows measured at the width and with the workers the list shows now.
    var exact: [Bool] = []
    /// The top of each row, as the last layout stacked them.
    var offsets: [CGFloat] = []
    var indexes: [String: Int] = [:]
    var columnX: CGFloat = 0
    var columnWidth: CGFloat = 0
    var tailTop: CGFloat = 0
    var tailHeight: CGFloat = 0
    var replyViews: [String: ReplyRowView] = [:]
    var hostedRows: [String: HostedSlot] = [:]
    var spareReplyViews: [ReplyRowView] = []
    var spareHostedRows: [HostedSlot] = []
    var sizer: NSHostingController<HostedRow>?
    weak var selected: ReplyTextView?
    var isMeasuringScheduled = false
    /// The links of the rows near the screen, as the list last told the model.
    var reportedLinks = ConversationLinks()
    /// When the width last changed. An animated width changes every frame, and each change makes all measuring start over.
    var widthChanged: CFAbsoluteTime = 0
    /// The list follows its end until the user scrolls away from it.
    private var isPinned = true {
        didSet { if isPinned { hasNewBelow = false } }
    }

    private(set) var hasNewBelow = false {
        didSet { if hasNewBelow != oldValue { newBelowChanged(hasNewBelow) } }
    }

    var newBelowChanged: (Bool) -> Void = { _ in }
    private var isAdjusting = false
    private var needsRelayout = false
    /// A row the user unfolds grows downwards, also at the end of the list, so what was clicked stays under the pointer.
    private var keepsTop = false
    private(set) lazy var tail = NSHostingController(rootView: HostedTail(model: model, session: tailSource.session, place: tailSource.place) { [weak self] in
        self?.tailChanged(to: $0)
    })

    var clip: NSClipView {
        scrollView.contentView
    }

    init(model: WorkspaceModel, session: ConversationSession, place: ConversationPlace) {
        self.model = model
        tailSource = (session, place)
        super.init(frame: .zero)
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.documentView = document
        addSubview(scrollView)
        tail.sizingOptions = []
        tail.safeAreaRegions = []
        document.addSubview(tail.view)
        replies.prepared = { [weak self] id, height in self?.prepared(id, height: height) ?? false }
        clip.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    func show(_ entries: [ConversationEntry], context: ReplyContext, live: [String: Bool]) {
        let contextChanged = context != self.context
        guard contextChanged || live != self.live || entries != self.entries else { return }
        if entries.last != self.entries.last { noteNewBelow() }
        let kept = anchor
        let relaid = contextChanged ? replies.forgetChanges(from: self.context, to: context) : []
        let old = (rows: rows, heights: heights, exact: exact, indexes: indexes)
        rows = []
        heights = []
        exact = []
        for entry in entries {
            guard let index = old.indexes[entry.id] else {
                rows.append(Row(entry: entry, liveIsRunning: live[entry.id]))
                heights.append(estimate(entry))
                exact.append(false)
                continue
            }
            let known = old.rows[index]
            let isSame = known.entry == entry && known.liveIsRunning == live[entry.id]
            if !isSame { replies.forget(entry.id) }
            rows.append(isSame ? known : Row(entry: entry, liveIsRunning: live[entry.id]))
            heights.append(old.heights[index])
            exact.append(old.exact[index] && isSame && !(relaid?.contains(entry.id) ?? known.isNative))
        }
        self.entries = entries
        self.context = context
        self.live = live
        indexes = Dictionary(rows.enumerated().map { ($1.entry.id, $0) }) { first, _ in first }
        relayout(keeping: kept)
    }

    override func layout() {
        super.layout()
        let kept = keepsTop ? rowAtTop : anchor
        let sizeChanged = scrollView.frame.size != bounds.size
        isAdjusting = true
        scrollView.frame = bounds
        isAdjusting = false
        let width = scrollView.contentSize.width
        let column = max(0, min(ConversationView.readingWidth, width - 2 * Self.gutter))
        columnX = ((width - column) / 2).rounded(.down)
        if column != columnWidth {
            widthChanged = CFAbsoluteTimeGetCurrent()
            columnWidth = column
            exact = Array(repeating: false, count: rows.count)
            replies.forgetLayouts()
            tailHeight = fit(tail)
            relayout(keeping: kept)
        } else if sizeChanged || needsRelayout {
            relayout(keeping: kept)
        }
        if keepsTop { isPinned = isAtEnd }
        keepsTop = false
        needsRelayout = false
    }

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        scheduleMeasuring()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            NSObject.cancelPreviousPerformRequests(withTarget: self)
            isMeasuringScheduled = false
            reportLinks(of: 0 ..< 0)
        } else {
            scheduleMeasuring()
        }
    }

    var anchor: Anchor {
        isPinned ? .end : rowAtTop
    }

    private var rowAtTop: Anchor {
        let top = clip.bounds.minY
        guard let index = index(at: top) else { return .offset(top) }
        return .row(rows[index].entry.id, top - offsets[index])
    }

    private var isAtEnd: Bool {
        clip.bounds.maxY >= document.frame.height - 2
    }

    /// Measuring the rows on screen can move them, which brings other rows on screen, so this repeats until none is left to measure.
    func relayout(keeping kept: Anchor? = nil) {
        guard columnWidth > 0 else { return }
        let anchor = kept ?? anchor
        var isSettled = false
        for _ in 0 ..< 6 where !isSettled {
            stack()
            restore(anchor)
            isSettled = !measureShown()
        }
        if !isSettled {
            stack()
            restore(anchor)
        }
        place()
        scheduleMeasuring()
    }

    private func stack() {
        var top = Self.padding
        offsets.removeAll(keepingCapacity: true)
        for (index, height) in heights.enumerated() {
            if index > 0, rows[index].isUsers { top += Self.turnGap }
            offsets.append(top)
            top += height + Self.spacing
        }
        tailTop = top
        if tailHeight > 0 { top += tailHeight } else if !rows.isEmpty { top -= Self.spacing }
        let size = NSSize(width: scrollView.contentSize.width, height: top + Self.padding)
        if document.frame.size != size { document.setFrameSize(size) }
    }

    private func restore(_ anchor: Anchor) {
        let limit = max(0, document.frame.height - clip.bounds.height)
        let target: CGFloat = switch anchor {
        case .end: limit
        case let .row(id, below): indexes[id].map { offsets[$0] + below } ?? clip.bounds.minY
        case let .offset(top): top
        }
        let top = min(max(target, 0), limit)
        guard abs(top - clip.bounds.minY) > 0.01 else { return }
        isAdjusting = true
        clip.scroll(to: NSPoint(x: 0, y: top))
        scrollView.reflectScrolledClipView(clip)
        isAdjusting = false
    }

    /// The rubber band at either end shows no new row, and a layout there would pull the list back.
    @objc private func scrolled() {
        guard !isAdjusting, columnWidth > 0 else { return }
        let visible = clip.bounds
        isPinned = isAtEnd
        guard visible.minY >= -0.5, visible.maxY <= document.frame.height + 0.5 else { return }
        relayout()
    }

    /// A reply came back from the background queue with its height.
    private func prepared(_ id: String, height: CGFloat) -> Bool {
        guard let index = indexes[id] else { return false }
        exact[index] = true
        if abs(heights[index] - height) > 0.5 {
            heights[index] = height
            relayoutSoon()
        }
        reportLinks()
        return rows(within: Self.nearby).contains(index)
    }

    private func tailChanged(to height: CGFloat) {
        guard abs(tailHeight - height.rounded(.up)) > 0.5 else { return }
        tailHeight = height.rounded(.up)
        relayoutSoon()
    }

    /// A row reports its height while SwiftUI lays it out, so the list moves the rows in the layout pass that follows.
    private func relayoutSoon() {
        needsRelayout = true
        needsLayout = true
    }
}

extension ConversationListView {
    func heightChanged(of id: String, to height: CGFloat) {
        guard let index = indexes[id], abs(heights[index] - height.rounded(.up)) > 0.5 else { return }
        heights[index] = height.rounded(.up)
        exact[index] = true
        keepsTop = true
        relayoutSoon()
    }

    func scrollToEnd() {
        isPinned = true
        relayout(keeping: .end)
    }

    func noteNewBelow() {
        if !isPinned { hasNewBelow = true }
    }
}

extension ConversationListView: ReplyRowHost {
    func showWorker(_ terminal: TerminalID) {
        model.previewWorker(terminal)
    }

    /// `key` is a row's id, or `<row>#<segment>` for a fold inside it.
    func toggleRow(_ key: String) {
        let id = key.split(separator: "#").first.map(String.init) ?? key
        guard let index = indexes[id] else { return }
        expansion.toggle(key)
        replies.forget(id)
        exact[index] = false
        relayout(keeping: rowAtTop)
        isPinned = isAtEnd
    }

    func jiraDetails(of key: JiraIssueKey) async -> IssueDetails? {
        await model.jiraDetails(of: key)
    }

    func selectionBegan(in view: ReplyTextView) {
        if selected !== view { selected?.setSelectedRange(NSRange(location: 0, length: 0)) }
        selected = view
    }
}

extension ConversationListView.Row {
    var isUsers: Bool {
        switch entry.item {
        case .user, .shell: true
        case .reply, .tools, .subagent, .compacted: false
        }
    }
}
