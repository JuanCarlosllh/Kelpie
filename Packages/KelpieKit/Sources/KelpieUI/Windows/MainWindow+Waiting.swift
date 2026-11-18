import AppKit
import KelpieCore
import SwiftUI

/// Without a notifier, as in tests, only the badge shows.
@MainActor
final class WaitingAlerts {
    var notices = WaitingNotices(launched: Date())
    var notifier: (any WaitingNotifying)?
    var isOn: () -> Bool = { true }
}

public extension MainWindow {
    func notifyWaiting(through notifier: any WaitingNotifying, isOn: @escaping () -> Bool) {
        waitingAlerts.notifier = notifier
        waitingAlerts.isOn = isOn
    }

    /// The Control Panel answers agents, and only the orchestrator's dashboard grants or refuses an approval.
    func openWaiting(_ kind: WaitingItem.Kind) {
        switch kind {
        case .agent: run(.showControlPanel)
        case .approval: run(.selectSpace, ["space": Space.orchestrator.argument])
        }
        if !window.isVisible { show() }
    }

    /// A clone request waits in the orchestrator's own terminal and has no worker to grant, so its buttons open the orchestrator.
    func act(on terminal: TerminalID, _ action: WaitingAction) {
        let isClone = workspace.layout(of: .orchestrator).terminals.contains(terminal)
        switch action {
        case .grant, .refuse:
            guard !isClone else { return openWaiting(.approval) }
            model.decideApproval(of: terminal, granted: action == .grant, note: "")
        case let .answer(option):
            model.answerAgent(terminal, option: option)
        }
    }
}

extension MainWindow {
    func syncWaiting() {
        let items = waitingItems()
        if model.waitingBadge != items.count { model.waitingBadge = items.count }
        let dockBadge = items.isEmpty ? nil : String(items.count)
        if NSApp.dockTile.badgeLabel != dockBadge { NSApp.dockTile.badgeLabel = dockBadge }
        toolbar.showWaiting(waitingBadgeView(), count: items.count)
        guard let notifier = waitingAlerts.notifier else { return }
        for item in waitingAlerts.notices.new(in: items, isActive: NSApp.isActive, isOn: waitingAlerts.isOn()) {
            notifier.notify(item, place: workspace.space(of: item.terminal).map { WindowTitle(of: $0, in: workspace).title } ?? "Kelpie")
        }
    }

    func waitingItems() -> [WaitingItem] {
        var approvals = (orchestration?.roster.workers ?? []).reduce(into: [TerminalID: PendingApproval]()) { found, worker in
            if let approval = worker.approval, let terminal = workspace.terminal(holding: worker.session) { found[terminal] = approval }
        }
        // A clone request has no worker, so the orchestrator's own terminal holds the oldest one.
        if let clone = orchestration?.cloneRequests.first, let terminal = workspace.layout(of: .orchestrator).terminals.first {
            approvals[terminal] = PendingApproval(summary: "Clone \(clone.url)", raised: clone.raised)
        }
        return WaitingItem.all(agents: agents.live, approvals: approvals)
    }

    private func waitingBadgeView() -> NSView {
        let badge = NSHostingView(rootView: WaitingBadge(model: model) { [weak self] in self?.run(.showControlPanel) })
        badge.sizingOptions = .intrinsicContentSize
        badge.setFrameSize(badge.fittingSize)
        return badge
    }
}
