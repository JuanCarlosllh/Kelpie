import AppKit
import KelpieCore

@MainActor
final class WindowToolbar: NSObject, NSToolbarDelegate {
    static let sidebarToggle = NSToolbarItem.Identifier("dev.kelpie.sidebar.toggle")
    static let history = NSToolbarItem.Identifier("dev.kelpie.history")
    static let inspectorSections = NSToolbarItem.Identifier("dev.kelpie.inspector.sections")

    var toggleSidebar: () -> Void = {}
    var toggleInspector: () -> Void = {}
    var selectInspectorSection: (InspectorSection) -> Void = { _ in }
    var takeStep: (HistoryStep) -> Void = { _ in }
    /// Kept here because the first sync shows the history before AppKit asks for the group.
    let back = WindowToolbar.item(for: .back)
    let forward = WindowToolbar.item(for: .forward)
    let sections = WindowToolbar.sectionGroup()
    private var canGoBack = false
    private var canGoForward = false
    private var shownSection: InspectorSection?

    override init() {
        super.init()
        for item in [back, forward] {
            item.target = self
            item.action = #selector(historyClicked)
        }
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

    func showHistory(canGoBack: Bool, canGoForward: Bool) {
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        back.validate()
        forward.validate()
    }

    func toolbarDefaultItemIdentifiers(_: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.sidebarToggle, .sidebarTrackingSeparator, Self.history, .flexibleSpace, .inspectorTrackingSeparator, .flexibleSpace, Self.inspectorSections]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar _: Bool) -> NSToolbarItem? {
        switch identifier {
        case Self.sidebarToggle: sidebarToggleItem()
        case Self.history: historyGroup()
        case Self.inspectorSections: sections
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
        default: true
        }
    }
}
