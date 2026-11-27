import AppKit
import KelpieCore
import SwiftUI

/// The card over a chip with live data. One shows at a time, once the pointer rests on a chip,
/// and it stays while the pointer moves from the chip onto it.
@MainActor
final class ChipCards {
    static let shared = ChipCards()
    private static let opening: Duration = .milliseconds(450)
    private static let closing: Duration = .milliseconds(250)

    private struct Hover {
        let card: ReplyCard
        let rect: NSRect
        let view: ReplyTextView
    }

    private var hovered: Hover?
    private var opener: Task<Void, Never>?
    private var closer: Task<Void, Never>?
    private var popover: NSPopover?
    private var shown: ReplyCard?
    private var isOverCard = false

    /// Nil when the pointer is over no chip with a card in `view`.
    func pointer(at found: (card: ReplyCard, rect: NSRect)?, in view: ReplyTextView) {
        guard let found else {
            if hovered?.view === view {
                hovered = nil
                opener?.cancel()
            }
            scheduleClose()
            return
        }
        if found.card == shown, popover?.isShown == true {
            closer?.cancel()
            return
        }
        guard hovered?.card != found.card || hovered?.view !== view else { return }
        hovered = Hover(card: found.card, rect: found.rect, view: view)
        opener?.cancel()
        opener = Task { [weak self] in
            try? await Task.sleep(for: Self.opening)
            guard !Task.isCancelled else { return }
            self?.open()
        }
    }

    func close() {
        opener?.cancel()
        closer?.cancel()
        hovered = nil
        popover?.close()
        popover = nil
        shown = nil
        isOverCard = false
    }

    private func scheduleClose() {
        guard popover != nil else { return }
        closer?.cancel()
        closer = Task { [weak self] in
            try? await Task.sleep(for: Self.closing)
            guard !Task.isCancelled, let self, !isOverCard, hovered?.card != shown else { return }
            close()
        }
    }

    private func open() {
        guard let hovered, hovered.view.window != nil else { return }
        popover?.close()
        let model = ChipCardModel(card: hovered.card)
        let content = NSHostingController(rootView: ChipCardView(model: model) { [weak self] isOver in self?.hovering(isOver) })
        content.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.behavior = .semitransient
        popover.animates = true
        popover.contentViewController = content
        popover.show(relativeTo: hovered.rect, of: hovered.view, preferredEdge: .maxY)
        self.popover = popover
        shown = hovered.card
        guard case let .jira(key, _) = hovered.card, let host = hovered.view.row?.host else { return }
        Task {
            model.details = await host.jiraDetails(of: key)
            model.isLoading = false
        }
    }

    private func hovering(_ isOver: Bool) {
        isOverCard = isOver
        if isOver { closer?.cancel() } else { scheduleClose() }
    }
}

@MainActor
@Observable
final class ChipCardModel {
    let card: ReplyCard
    var details: IssueDetails?
    var isLoading: Bool

    init(card: ReplyCard) {
        self.card = card
        if case .jira = card { isLoading = true } else { isLoading = false }
    }
}

/// What the chip knows shows at once. A Jira issue's assignee, priority and last update follow once Jira answers.
struct ChipCardView: View {
    let model: ChipCardModel
    let onHover: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                icon.frame(width: 16, height: 16)
                Text(reference).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 16)
                Text(state.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(nsColor: ReplyStyle.ink(state.tint)))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(nsColor: ReplyStyle.lozengeFill(state.tint)), in: .rect(cornerRadius: 4, style: .continuous))
            }
            Text(title).font(.headline).lineLimit(4).fixedSize(horizontal: false, vertical: true)
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) { rows }
                .font(.callout)
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
        .onHover(perform: onHover)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var icon: some View {
        switch model.card {
        case let .jira(_, issue):
            if let image = issue.icon { Image(nsImage: image).resizable().scaledToFit() } else { Image(systemName: "ticket") }
        case let .gitHub(_, item):
            Image(systemName: item.kind == .pullRequest ? "arrow.triangle.pull" : "smallcircle.filled.circle")
        }
    }

    private var reference: String {
        switch model.card {
        case let .jira(key, _): key.rawValue
        case let .gitHub(reference, _): reference
        }
    }

    private var title: String {
        switch model.card {
        case let .jira(_, issue): issue.summary
        case let .gitHub(_, item): item.title
        }
    }

    private var state: (label: String, tint: StatusTint) {
        switch model.card {
        case let .jira(_, issue): (issue.status, issue.category.statusTint)
        case let .gitHub(_, item): (item.stateLabel, item.stateTint)
        }
    }

    @ViewBuilder private var rows: some View {
        switch model.card {
        case .jira:
            if model.isLoading {
                GridRow { ProgressView().controlSize(.small).gridCellColumns(2) }
            } else if let details = model.details {
                row("person", "Assignee", details.assignee?.name ?? "Unassigned")
                if let priority = details.priority { row("flag", "Priority", priority) }
                if let updated = details.updated { row("clock", "Updated", updated.formatted(.relative(presentation: .named))) }
            }
        case let .gitHub(_, item):
            if let author = item.author { row("person", "Author", author) }
            if let checks = item.checks { row("checkmark.seal", "Checks", Self.label(of: checks)) }
            if let updated = item.updated { row("clock", "Updated", updated.formatted(.relative(presentation: .named))) }
        }
    }

    private func row(_ symbol: String, _ label: String, _ value: String) -> some View {
        GridRow {
            Label(label, systemImage: symbol).foregroundStyle(.secondary)
            Text(value).lineLimit(1)
        }
    }

    private static func label(of checks: CheckOutcome) -> String {
        switch checks {
        case .passed: "Passing"
        case .failing: "Failing"
        case .running: "Running"
        case .skipped: "Skipped"
        }
    }
}
