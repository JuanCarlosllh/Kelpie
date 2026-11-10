import AppKit
import KelpieCore
import SwiftUI

extension MainWindow: ClaudeUsageConfiguring {
    public func startClaudeUsage(
        _ finder: any ClaudeUsageFinding, history: (any UsageHistoryStoring)?, activity: (any ClaudeActivityReading)?, visibility: ClaudeUsageVisibility,
    ) {
        claudeUsage.visibility = visibility
        let badge = NSHostingView(rootView: UsageBadge(tasks: claudeUsage) { [weak self] in self?.run(.showClaudeUsage) })
        badge.sizingOptions = .intrinsicContentSize
        badge.setFrameSize(badge.fittingSize)
        toolbar.showUsage(badge, isShown: visibility.isShown)
        claudeUsage.start(finder: finder, history: history, activity: activity) { [weak self] in
            guard let self else { return false }
            return NSApp.isActive && window.isVisible
        }
    }

    public func apply(_ visibility: ClaudeUsageVisibility) {
        guard claudeUsage.visibility != visibility else { return }
        claudeUsage.visibility = visibility
        toolbar.showUsage(nil, isShown: visibility.isShown)
        if visibility.isShown { claudeUsage.askSoon() } else { usagePopover.close() }
    }

    /// Without a tab it toggles the popover. With one it opens on that tab, or switches to it while the popover shows.
    /// A toolbar folded into its overflow menu has no badge on screen, so the popover then hangs from the window's top corner.
    func showClaudeUsage(_ tab: UsageTab?) throws(CommandError) {
        guard claudeUsage.visibility.isShown else { throw .invalidArguments("Claude usage is turned off in Settings") }
        if let tab { claudeUsage.tab = tab }
        if tab == nil || !usagePopover.isShown {
            if !window.isVisible { show() }
            let badge = toolbar.usage.view.flatMap { $0.window == nil ? nil : $0 }
            let anchor = badge ?? window.contentView ?? NSView()
            usagePopover.toggle(tasks: claudeUsage, anchor: anchor, actions: usageActions)
            if usagePopover.isShown { claudeUsage.askSoon(asked: true) }
        }
        readActivityIfShown()
    }

    func refreshClaudeUsage() async {
        await claudeUsage.ask(asked: true)
    }

    private var usageActions: UsagePopoverView.Actions {
        UsagePopoverView.Actions(
            refresh: { [weak self] in self?.run(.refreshClaudeUsage) },
            select: { [weak self] tab in self?.run(.showClaudeUsage, ["tab": tab.rawValue]) },
        )
    }

    private func readActivityIfShown() {
        guard usagePopover.isShown, claudeUsage.tab == .activity else { return }
        let workspaces = workspacesRoot
        Task { [weak self] in
            await self?.claudeUsage.readActivity { folder in
                self?.workspace.activityPlace(of: folder, workspaces: workspaces)
                    ?? ClaudeActivity.Place(repo: URL(fileURLWithPath: folder).lastPathComponent)
            }
        }
    }
}
