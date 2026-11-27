import AppKit
import KelpieCore
import SwiftUI

/// A row that SwiftUI draws, in a hosting controller that the list hands to another row once this one scrolls away.
@MainActor
final class HostedSlot {
    let controller: NSHostingController<HostedRow>
    private(set) var entry: ConversationEntry
    private(set) var liveIsRunning: Bool?

    init(_ row: HostedRow) {
        entry = row.entry
        liveIsRunning = row.liveIsRunning
        controller = NSHostingController(rootView: row)
        controller.sizingOptions = []
        controller.safeAreaRegions = []
    }

    func show(_ row: HostedRow) {
        guard row.entry != entry || row.liveIsRunning != liveIsRunning else { return }
        entry = row.entry
        liveIsRunning = row.liveIsRunning
        controller.rootView = row
    }
}

extension ConversationListView {
    func fit(_ controller: NSHostingController<some View>) -> CGFloat {
        controller.sizeThatFits(in: CGSize(width: columnWidth, height: 0)).height.rounded(.up)
    }

    /// True when a row on screen, or close to it, turned out to have another height than the list stacked it with.
    func measureShown() -> Bool {
        var changed = false
        for index in rows(within: Self.reach) where !exact[index] {
            changed = measure(index, building: true) || changed
        }
        return changed
    }

    /// `building` keeps the view of a row that SwiftUI draws, which a row about to show needs anyway.
    private func measure(_ index: Int, building: Bool) -> Bool {
        let row = rows[index]
        let height: CGFloat
        if row.isNative {
            height = layout(of: row).height
        } else if building || hostedRows[row.entry.id] != nil {
            height = fit(hostedSlot(for: row).controller)
        } else {
            let root = HostedRow(entry: row.entry, liveIsRunning: row.liveIsRunning, expansion: expansion, speaker: context.speaker)
            let sizer = sizer ?? NSHostingController(rootView: root)
            sizer.rootView = root
            self.sizer = sizer
            height = fit(sizer)
        }
        exact[index] = true
        guard abs(heights[index] - height) > 0.5 else { return false }
        heights[index] = height
        return true
    }

    private func hostedSlot(for row: Row) -> HostedSlot {
        let id = row.entry.id
        let root = HostedRow(entry: row.entry, liveIsRunning: row.liveIsRunning, expansion: expansion, speaker: context.speaker) { [weak self] in
            self?.heightChanged(of: id, to: $0)
        }
        if let slot = hostedRows[id] {
            slot.show(root)
            return slot
        }
        let slot = spareHostedRows.popLast() ?? HostedSlot(root)
        slot.show(root)
        hostedRows[id] = slot
        return slot
    }

    /// Gives each row near the screen its view and frame, and takes the views of the rows that scrolled far away.
    func place() {
        let shown = rows(within: Self.reach)
        let kept = rows(within: 3 * Self.reach)
        let visible = clip.bounds
        var keptIDs: Set<String> = []
        for index in kept {
            let row = rows[index]
            let id = row.entry.id
            let isBuilt = replyViews[id] != nil || hostedRows[id] != nil
            guard shown.contains(index) || (isBuilt && exact[index]) else { continue }
            keptIDs.insert(id)
            let frame = NSRect(x: columnX, y: offsets[index], width: columnWidth, height: heights[index])
            let view = row.isNative ? replyView(for: row) : hostedSlot(for: row).controller.view
            if view.frame != frame { view.frame = frame }
            if view.superview !== document { document.addSubview(view) }
            (view as? ReplyRowView)?.reveal(
                (visible.minY - Self.reach - frame.minY) ... (visible.maxY + Self.reach - frame.minY),
                keeping: (visible.minY - 3 * Self.reach - frame.minY) ... (visible.maxY + 3 * Self.reach - frame.minY),
            )
        }
        for (id, view) in replyViews where !keptIDs.contains(id) {
            view.clear()
            view.removeFromSuperview()
            spareReplyViews.append(view)
            replyViews[id] = nil
        }
        for (id, slot) in hostedRows where !keptIDs.contains(id) {
            slot.controller.view.removeFromSuperview()
            spareHostedRows.append(slot)
            hostedRows[id] = nil
        }
        let frame = NSRect(x: columnX, y: tailTop, width: columnWidth, height: tailHeight)
        if tail.view.frame != frame { tail.view.frame = frame }
        let nearby = rows(within: Self.nearby)
        if replies.layoutCount > max(256, 2 * nearby.count) { replies.keepLayouts(of: Set(nearby.map { rows[$0].entry.id })) }
        reportLinks()
    }

    /// The window asks Jira and GitHub about what the rows near the screen link to, so their chips can show it.
    func reportLinks(of shown: Range<Int>? = nil) {
        var links = ConversationLinks()
        for index in shown ?? rows(within: Self.nearby) {
            for key in replies.links(of: rows[index].entry.id) {
                switch key {
                case let .jira(issue): links.jira.insert(issue)
                case let .gitHub(number): links.gitHub.insert(number)
                case .pullRequest, .jiraProject: break
                }
            }
        }
        guard links != reportedLinks else { return }
        reportedLinks = links
        model.mentionLinks(links, from: ObjectIdentifier(self))
    }

    private func replyView(for row: Row) -> ReplyRowView {
        let view = replyViews[row.entry.id] ?? spareReplyViews.popLast() ?? ReplyRowView()
        view.host = self
        replyViews[row.entry.id] = view
        let copied: String? = switch row.entry.item {
        case let .reply(text, _), let .user(text, _): text
        default: nil
        }
        view.show(layout(of: row), id: row.entry.id, copied: copied, date: row.entry.item.date)
        return view
    }

    private func layout(of row: Row) -> ReplyLayout {
        replies.layout(
            of: row.entry, width: columnWidth, context: context, isOpen: expansion.isOpen(row.entry.id), unfolded: expansion.unfolded(of: row.entry.id),
        )
    }

    /// Replies go to the background queue, nearest first. The other rows are measured here a few milliseconds at a time,
    /// so the scroller soon tells the truth without holding up a frame.
    func scheduleMeasuring() {
        guard !isMeasuringScheduled, window != nil, !inLiveResize else { return }
        let isSettling = CFAbsoluteTimeGetCurrent() - widthChanged < 0.2
        if !isSettling { prepareNearby() }
        guard exact.contains(false) else { return }
        isMeasuringScheduled = true
        perform(#selector(measureAhead), with: nil, afterDelay: isSettling ? 0.2 : 0.002, inModes: [.default])
    }

    /// A reply near the screen whose layout was let go gets it back before it shows.
    private func prepareNearby() {
        for index in rows(within: Self.nearby) where exact[index] && rows[index].isComposedAhead {
            prepare(rows[index])
        }
    }

    @objc private func measureAhead() {
        isMeasuringScheduled = false
        guard window != nil, columnWidth > 0, !rows.isEmpty else { return }
        let deadline = CFAbsoluteTimeGetCurrent() + 0.002
        let middle = index(at: clip.bounds.midY) ?? 0
        var changed = false
        var isWaiting = false
        for distance in 0 ..< rows.count {
            for index in Set([middle - distance, middle + distance]) where rows.indices.contains(index) && !exact[index] {
                if rows[index].isComposedAhead {
                    prepare(rows[index])
                } else if CFAbsoluteTimeGetCurrent() < deadline {
                    changed = measure(index, building: false) || changed
                } else {
                    isWaiting = true
                }
            }
        }
        if changed { relayout() } else if isWaiting { scheduleMeasuring() }
    }
}

extension ConversationListView {
    /// The last row that starts at or above `top`.
    func index(at top: CGFloat) -> Int? {
        var low = 0
        var high = offsets.count
        while low < high {
            let middle = (low + high) / 2
            if offsets[middle] <= top { low = middle + 1 } else { high = middle }
        }
        return low > 0 ? low - 1 : nil
    }

    /// The rows that reach into the screen or `reach` points past it.
    func rows(within reach: CGFloat) -> Range<Int> {
        let visible = clip.bounds
        let first = index(at: visible.minY - reach) ?? 0
        var end = first
        while end < offsets.count, offsets[end] < visible.maxY + reach { end += 1 }
        return first ..< end
    }

    func estimate(_ entry: ConversationEntry) -> CGFloat {
        switch entry.item {
        case let .reply(text, _):
            max(16, CGFloat(text.utf8.count) * 7 / max(columnWidth, 300) * 18 + CGFloat(entry.blocks.count) * 8)
        case let .user(text, _): 32 + CGFloat(text.utf8.count / 90) * 16
        case .shell: 58
        case .tools, .subagent, .compacted: 16
        }
    }
}

extension ConversationListView {
    func prepare(_ row: Row) {
        let id = row.entry.id
        replies.prepare(row.entry, width: columnWidth, context: context, isOpen: expansion.isOpen(id), unfolded: expansion.unfolded(of: id))
    }
}
