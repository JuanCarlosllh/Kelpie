import AppKit
import KelpieCore

@MainActor
final class WindowToolbar: NSObject, NSToolbarDelegate {
    static let sidebarToggle = NSToolbarItem.Identifier("dev.kelpie.sidebar.toggle")
    static let history = NSToolbarItem.Identifier("dev.kelpie.history")
    static let inspectorSections = NSToolbarItem.Identifier("dev.kelpie.inspector.sections")
    static let claudeUsage = NSToolbarItem.Identifier("dev.kelpie.claude.usage")
    static let waiting = NSToolbarItem.Identifier("dev.kelpie.waiting")
    static let branchReview = NSToolbarItem.Identifier("dev.kelpie.branch.review")
    static let update = NSToolbarItem.Identifier("dev.kelpie.update")

    var toggleSidebar: () -> Void = {}
    var toggleInspector: () -> Void = {}
    var selectInspectorSection: (InspectorSection) -> Void = { _ in }
    var takeStep: (HistoryStep) -> Void = { _ in }
    var reviewBranch: () -> Void = {}
    var restartToUpdate: () -> Void = {}
    /// Kept here because the first sync shows the history before AppKit asks for the group.
    let back = WindowToolbar.item(for: .back)
    let forward = WindowToolbar.item(for: .forward)
    let sections = WindowToolbar.sectionGroup()
    let usage = WindowToolbar.usageItem()
    let waitingBadge = WindowToolbar.waitingItem()
    let branchReviewButton = WindowToolbar.branchReviewItem()
    let updateButton = WindowToolbar.updateItem()
    private var canGoBack = false
    private var canGoForward = false
    private var canReviewBranch = false
    private var shownSection: InspectorSection?

    override init() {
        super.init()
        for item in [back, forward] {
            item.target = self
            item.action = #selector(historyClicked)
        }
        branchReviewButton.target = self
        branchReviewButton.action = #selector(branchReviewClicked)
        updateButton.target = self
        updateButton.action = #selector(updateClicked)
        sections.target = self
        sections.action = #selector(sectionClicked)
        showInspector(nil)
    }

    /// The shown section is highlighted, and none while the inspector is hidden.
    func showInspector(_ section: InspectorSection?) {
        shownSection = section
        for (index, each) in InspectorSection.allCases.enumerated() {
            sections.setSelected(each == section, at: index)
        }
    }

    /// Validation makes AppKit lay out the whole toolbar, so an unchanged answer is not sent again.
    func showHistory(canGoBack: Bool, canGoForward: Bool) {
        guard canGoBack != self.canGoBack || canGoForward != self.canGoForward else { return }
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        back.validate()
        forward.validate()
    }

    func showBranchReview(isEnabled: Bool, isShown: Bool) {
        let style: NSToolbarItem.Style = isShown ? .prominent : .plain
        if branchReviewButton.style != style {
            branchReviewButton.style = style
            branchReviewButton.toolTip = isShown ? "Close the review of the branch" : "Review every change of the branch since it left main"
        }
        guard isEnabled != canReviewBranch else { return }
        canReviewBranch = isEnabled
        branchReviewButton.validate()
    }

    /// AppKit keeps one item after the inspector separator while the inspector is hidden, so Review Branch sits before it.
    func toolbarDefaultItemIdentifiers(_: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            Self.sidebarToggle, .sidebarTrackingSeparator, Self.history, .flexibleSpace, Self.update, Self.waiting, Self.claudeUsage,
            .space, Self.branchReview, .inspectorTrackingSeparator, .flexibleSpace, Self.inspectorSections,
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar _: Bool) -> NSToolbarItem? {
        switch identifier {
        case Self.sidebarToggle: sidebarToggleItem()
        case Self.history: historyGroup()
        case Self.inspectorSections: sections
        case Self.claudeUsage: usage
        case Self.waiting: waitingBadge
        case Self.branchReview: branchReviewButton
        case Self.update: updateButton
        default: nil
        }
    }

    private func sidebarToggleItem() -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: Self.sidebarToggle)
        item.label = "Sidebar"
        item.toolTip = "Show or hide the sidebar"
        item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: CommandDescriptor.toggleSidebar.title)
        item.isBordered = true
        item.target = self
        item.action = #selector(sidebarToggleClicked)
        return item
    }

    private static func sectionGroup() -> NSToolbarItemGroup {
        let sections = InspectorSection.allCases
        let group = NSToolbarItemGroup(
            itemIdentifier: inspectorSections,
            images: sections.map { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: $0.title) ?? NSImage() },
            selectionMode: .selectAny,
            labels: sections.map(\.title),
            target: nil,
            action: nil,
        )
        group.label = "Inspector"
        // Automatic folds the group into a pull-down once its space runs short, and four sections did.
        group.controlRepresentation = .expanded
        group.visibilityPriority = .high
        for (item, section) in zip(group.subitems, sections) {
            item.toolTip = "Show \(section.title) in the inspector"
        }
        return group
    }

    /// Hidden until the window hands it its view, and the first to fold away when the toolbar runs short of room.
    private static func usageItem() -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: claudeUsage)
        item.label = CommandDescriptor.showClaudeUsage.title
        item.visibilityPriority = .low
        item.isHidden = true
        return item
    }

    func showUsage(_ view: NSView?, isShown: Bool) {
        if let view { usage.view = view }
        usage.isHidden = !isShown || usage.view == nil
    }

    /// Hidden at zero. It folds away after the usage badge, because it says more.
    private static func waitingItem() -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: waiting)
        item.label = "Waiting"
        item.visibilityPriority = .standard
        item.isHidden = true
        return item
    }

    func showWaiting(_ view: @autoclosure () -> NSView, count: Int) {
        if waitingBadge.view == nil, count > 0 { waitingBadge.view = view() }
        waitingBadge.isHidden = count == 0 || waitingBadge.view == nil
    }

    /// Shown only while a downloaded update waits, and kept after the others when the toolbar runs short of room.
    private static func updateItem() -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: update)
        item.label = CommandDescriptor.restartToUpdate.title
        item.title = CommandDescriptor.restartToUpdate.title
        item.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: CommandDescriptor.restartToUpdate.title)
        item.style = .prominent
        item.isBordered = true
        item.visibilityPriority = .high
        item.isHidden = true
        return item
    }

    func showUpdate(_ version: SemanticVersion?) {
        updateButton.isHidden = version == nil
        updateButton.toolTip = version.map { "Restart into Kelpie \($0). Terminals keep running." }
    }

    private static func branchReviewItem() -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: branchReview)
        item.label = "Review Branch"
        item.toolTip = "Review every change of the branch since it left main"
        item.image = NSImage(systemSymbolName: "plus.forwardslash.minus", accessibilityDescription: "Review Branch")
        item.isBordered = true
        return item
    }

    private func historyGroup() -> NSToolbarItemGroup {
        let group = NSToolbarItemGroup(itemIdentifier: Self.history)
        group.subitems = [back, forward]
        group.controlRepresentation = .expanded
        group.isNavigational = true
        return group
    }

    private static func item(for step: HistoryStep) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: NSToolbarItem.Identifier("dev.kelpie.history.\(step)"))
        item.label = step.command.title
        item.toolTip = step == .back ? "Show the tab you were in before" : "Show the tab you left with Back"
        item.image = NSImage(systemSymbolName: step == .back ? "chevron.left" : "chevron.right", accessibilityDescription: step.command.title)
        item.isBordered = true
        return item
    }

    @objc private func sidebarToggleClicked() {
        toggleSidebar()
    }

    /// A single selection group cannot clear its selection, so a click flips one segment of a multiple selection group.
    @objc private func sectionClicked(_ group: NSToolbarItemGroup) {
        let shown = shownSection.flatMap(InspectorSection.allCases.firstIndex(of:))
        guard let index = InspectorSection.allCases.indices.first(where: { group.isSelected(at: $0) != ($0 == shown) }) else { return }
        let section = InspectorSection.allCases[index]
        showInspector(shownSection)
        if section == shownSection {
            toggleInspector()
        } else {
            selectInspectorSection(section)
        }
    }

    @objc private func branchReviewClicked() {
        reviewBranch()
    }

    @objc private func updateClicked() {
        restartToUpdate()
    }

    @objc private func historyClicked(_ sender: NSToolbarItem) {
        takeStep(sender === back ? .back : .forward)
    }
}

/// AppKit enables any item whose target takes its action, so the arrows answer from the history.
extension WindowToolbar: NSToolbarItemValidation {
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        switch item {
        case back: canGoBack
        case forward: canGoForward
        case branchReviewButton: canReviewBranch
        default: true
        }
    }
}
