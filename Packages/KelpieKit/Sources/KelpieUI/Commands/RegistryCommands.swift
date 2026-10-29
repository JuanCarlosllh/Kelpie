import KelpieCore
import SwiftUI

public struct RegistryCommands: Commands {
    private let window: @MainActor () -> MainWindow

    public init(window: @escaping @MainActor () -> MainWindow) {
        self.window = window
    }

    public var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(CommandDescriptor.newTerminal.title) { window().run(.newTerminal) }
                .keyboardShortcut("t")
            Button(CommandDescriptor.addProject.title) { window().chooseProject() }
                .keyboardShortcut("o")
        }
        CommandGroup(replacing: .saveItem) {
            Button(CommandDescriptor.closeTerminal.title) { window().closeFromMenu(terminal: true) }
                .keyboardShortcut("w")
            Button(CommandDescriptor.closeWindow.title) { window().closeFromMenu(terminal: false) }
                .keyboardShortcut("w", modifiers: [.command, .shift])
        }
    }
}
