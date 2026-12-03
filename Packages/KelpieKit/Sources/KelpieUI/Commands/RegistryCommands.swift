import KelpieCore
import SwiftUI

public struct RegistryCommands: Commands {
    private let model: WorkspaceModel
    private let window: @MainActor () -> MainWindow

    public init(model: WorkspaceModel, window: @escaping @MainActor () -> MainWindow) {
        self.model = model
        self.window = window
    }

    public var body: some Commands {
        // Find and Find Next reach the text view through the responder chain, which opens its find bar.
        TextEditingCommands()
        CommandGroup(after: .appInfo) {
            Button(CommandDescriptor.checkForUpdates.title) { window().checkForUpdatesFromMenu() }
        }
        CommandGroup(replacing: .appSettings) {
            Button(CommandDescriptor.openSettings.title) { window().run(.openSettings) }
                .keyboardShortcut(",")
        }
        CommandGroup(replacing: .newItem) {
            Button(CommandDescriptor.newTerminal.title) { window().run(.newTerminal) }
                .keyboardShortcut("t")
            Button(CommandDescriptor.newConversation.title) { window().run(.newConversation) }
                .disabled(model.selected == .orchestrator)
            Button(CommandDescriptor.openBrowser.title) { window().run(.openBrowser) }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            Button(CommandDescriptor.focusBrowserURL.title) { window().browserFromMenu(.focusBrowserURL) }
                .keyboardShortcut("l")
            Button("Split Right") { window().run(.splitPane, ["direction": Side.right.rawValue]) }
                .keyboardShortcut("d")
            Button("Split Down") { window().run(.splitPane, ["direction": Side.down.rawValue]) }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Button(CommandDescriptor.addProject.title) { window().chooseProject() }
                .keyboardShortcut("o")
            Button(CommandDescriptor.installExtension.title) { window().chooseExtension() }
        }
        CommandGroup(replacing: .printItem) {
            Button(CommandDescriptor.printBrowser.title) { window().browserFromMenu(.printBrowser) }
                .keyboardShortcut("p")
        }
        CommandGroup(replacing: .saveItem) {
            Button(CommandDescriptor.saveFile.title) { window().saveFromMenu() }
                .keyboardShortcut("s")
            Divider()
            Button(CommandDescriptor.closeTerminal.title) { window().closeFromMenu(terminal: true) }
                .keyboardShortcut("w")
            Button(CommandDescriptor.closeOtherTerminals.title) { window().confirmCloseOthers(nil) }
                .keyboardShortcut("w", modifiers: [.command, .option])
            Button(CommandDescriptor.closeWindow.title) { window().closeFromMenu(terminal: false) }
                .keyboardShortcut("w", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .sidebar) {
            Button(model.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar") { window().run(.toggleSidebar) }
                .keyboardShortcut("s", modifiers: [.command, .control])
            Button(CommandDescriptor.focusSidebar.title) { window().run(.focusSidebar) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Button(CommandDescriptor.searchSidebar.title) { window().run(.searchSidebar) }
                .keyboardShortcut("f", modifiers: [.command, .option])
            SidebarGroupingPicker(model: model)
            ProjectOrderPicker(model: model)
            Button(model.isInspectorPresented ? "Hide Inspector" : "Show Inspector") { window().run(.toggleInspector) }
                .keyboardShortcut("i", modifiers: [.command, .control])
            Button("Show \(CommandDescriptor.showControlPanel.title)") { window().run(.showControlPanel) }
                .keyboardShortcut("a", modifiers: [.command, .shift])
            Button("Show \(CommandDescriptor.showClaudeUsage.title)") { window().run(.showClaudeUsage) }
            Divider()
            Button("Show Conversation") { window().showFocusedTab(.conversation) }
                .keyboardShortcut("1", modifiers: [.command, .option])
            Button("Show Terminal") { window().showFocusedTab(.terminal) }
                .keyboardShortcut("2", modifiers: [.command, .option])
            Divider()
            Button(CommandDescriptor.reloadBrowser.title) { window().browserFromMenu(.reloadBrowser) }
                .keyboardShortcut("r")
            Button(CommandDescriptor.inspectBrowser.title) { window().browserFromMenu(.inspectBrowser) }
                .keyboardShortcut("i", modifiers: [.command, .option])
            Divider()
            Button(CommandDescriptor.zoomInBrowser.title) { window().browserFromMenu(.zoomInBrowser) }
                .keyboardShortcut("=")
            Button(CommandDescriptor.zoomOutBrowser.title) { window().browserFromMenu(.zoomOutBrowser) }
                .keyboardShortcut("-")
            Button(CommandDescriptor.actualSizeBrowser.title) { window().browserFromMenu(.actualSizeBrowser) }
                .keyboardShortcut("0")
        }
        // SwiftUI refreshes a disabled state only when the menu opens, so a disabled item would keep its key off.
        CommandMenu("Go") {
            Button(CommandDescriptor.goBack.title) { window().run(.goBack) }
                .keyboardShortcut("[")
            Button(CommandDescriptor.goForward.title) { window().run(.goForward) }
                .keyboardShortcut("]")
        }
        ProjectMenu(model: model, window: window)
        OrchestratorMenu(model: model, window: window)
        CommandMenu("Pane") {
            Button("Show Previous Tab") { window().run(.selectTerminal, ["direction": "previous"]) }
                .keyboardShortcut("[", modifiers: [.command, .shift])
            Button("Show Next Tab") { window().run(.selectTerminal, ["direction": "next"]) }
                .keyboardShortcut("]", modifiers: [.command, .shift])
            Divider()
            Button("Previous Pane") { window().run(.focusPane, ["direction": "previous"]) }
                .keyboardShortcut("[", modifiers: [.command, .control])
            Button("Next Pane") { window().run(.focusPane, ["direction": "next"]) }
                .keyboardShortcut("]", modifiers: [.command, .control])
            ForEach(Self.arrows, id: \.side) { arrow in
                Button("Focus \(arrow.name)") { window().run(.focusPane, ["direction": arrow.side.rawValue]) }
                    .keyboardShortcut(arrow.key, modifiers: [.command, .option])
            }
            Divider()
            ForEach(Self.arrows, id: \.side) { arrow in
                Button("Resize \(arrow.name)") { window().run(.resizePane, ["direction": arrow.side.rawValue]) }
                    .keyboardShortcut(arrow.key, modifiers: [.command, .control])
            }
            Button(CommandDescriptor.equalizePanes.title) { window().run(.equalizePanes) }
                .keyboardShortcut("=", modifiers: [.command, .control])
            Button(CommandDescriptor.zoomPane.title) { window().run(.zoomPane) }
                .keyboardShortcut(.return, modifiers: [.command, .shift])
        }
    }

    private struct Arrow {
        let side: Side
        let name: String
        let key: KeyEquivalent
    }

    private static let arrows = [
        Arrow(side: .left, name: "Left", key: .leftArrow),
        Arrow(side: .right, name: "Right", key: .rightArrow),
        Arrow(side: .up, name: "Up", key: .upArrow),
        Arrow(side: .down, name: "Down", key: .downArrow),
    ]
}
