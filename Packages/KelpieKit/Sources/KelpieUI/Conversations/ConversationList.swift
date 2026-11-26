import AppKit
import KelpieCore
import SwiftUI

/// The conversation's rows in an AppKit scroll view, because a lazy stack builds a long reply in one frame and guesses the heights above it.
struct ConversationList: NSViewRepresentable {
    let entries: [ConversationEntry]
    let context: ReplyContext
    /// Whether the hooks say a subagent still runs, by the id of its row.
    let live: [String: Bool]
    let model: WorkspaceModel
    let session: ConversationSession
    let place: ConversationPlace
    let proxy: ConversationListProxy

    func makeNSView(context _: Context) -> ConversationListView {
        let view = ConversationListView(model: model, session: session, place: place)
        proxy.view = view
        view.newBelowChanged = { [weak proxy] in proxy?.hasNewBelow = $0 }
        return view
    }

    func updateNSView(_ view: ConversationListView, context _: Context) {
        view.show(entries, context: context, live: live)
    }

    /// The list fills what it is offered. Without this SwiftUI asks AppKit for a fitting size, which walks every row view.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView _: ConversationListView, context _: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

@MainActor
@Observable
final class ConversationListProxy {
    @ObservationIgnored fileprivate weak var view: ConversationListView?
    /// Something arrived below the screen since the user scrolled away from the end.
    fileprivate(set) var hasNewBelow = false

    func scrollToEnd() {
        view?.scrollToEnd()
    }

    func noteNewBelow() {
        view?.noteNewBelow()
    }
}

/// Which rows are unfolded. The list builds a row's view again when it scrolls back, so the row cannot keep this itself.
@MainActor
@Observable
final class RowExpansion {
    private var open: Set<String> = []

    func isOpen(_ id: String) -> Bool {
        open.contains(id)
    }

    func toggle(_ id: String) {
        if open.remove(id) == nil { open.insert(id) }
    }

    /// The segments of a reply whose long code the user opened, kept as `<row>#<segment>`.
    func unfolded(of row: String) -> Set<Int> {
        let prefix = "\(row)#"
        return Set(open.compactMap { $0.hasPrefix(prefix) ? Int($0.dropFirst(prefix.count)) : nil })
    }

    func binding(for id: String) -> Binding<Bool> {
        Binding {
            self.open.contains(id)
        } set: { isOpen in
            if isOpen { self.open.insert(id) } else { self.open.remove(id) }
        }
    }
}

/// A row that SwiftUI draws inside the list. It reports its height, because unfolding it or loading its image changes it.
struct HostedRow: View {
    let entry: ConversationEntry
    let liveIsRunning: Bool?
    let expansion: RowExpansion
    var speaker = "Claude Code"
    var onHeight: (CGFloat) -> Void = { _ in }

    var body: some View {
        ConversationRow(entry: entry, liveIsRunning: liveIsRunning, expansion: expansion, speaker: speaker)
            .reportingHeight(onHeight)
            .id(entry.id)
    }
}

/// What closes the list: messages the transcript does not show yet, the thinking line and the agent's prompt.
struct HostedTail: View {
    let model: WorkspaceModel
    let session: ConversationSession
    let place: ConversationPlace
    let onHeight: (CGFloat) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: ConversationListView.spacing) { ConversationTail(model: model, session: session, place: place) }
            .reportingHeight(onHeight)
    }
}

private extension View {
    /// The row takes the list's width and its own height, whatever frame the list gave it before it knew that height.
    func reportingHeight(_ report: @escaping (CGFloat) -> Void) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { report($0) }
            .frame(maxHeight: .infinity, alignment: .top)
    }
}
