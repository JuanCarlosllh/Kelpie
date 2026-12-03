import KelpieCore

extension MainWindow {
    func wireToolbar() {
        toolbar.toggleSidebar = { [weak self] in self?.run(.toggleSidebar) }
        toolbar.toggleInspector = { [weak self] in self?.run(.toggleInspector) }
        toolbar.selectInspectorSection = { [weak self] in self?.run(.selectInspectorSection, ["section": $0.rawValue]) }
        toolbar.takeStep = { [weak self] in self?.run($0.command) }
        toolbar.reviewBranch = { [weak self] in self?.toggleBranchReview() }
        toolbar.restartToUpdate = { [weak self] in self?.run(.restartToUpdate) }
    }
}
