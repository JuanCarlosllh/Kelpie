import KelpieCore
import SwiftUI

public struct RegistryCommands: Commands {
    private let registry: CommandRegistry

    public init(registry: CommandRegistry) {
        self.registry = registry
    }

    public var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(CommandDescriptor.newWindow.title) { run(.newWindow) }
                .keyboardShortcut("n")
            Button(CommandDescriptor.newTerminal.title) { run(.newTerminal) }
                .keyboardShortcut("t")
        }
    }

    private func run(_ descriptor: CommandDescriptor) {
        Task {
            do {
                try await registry.run(descriptor.id)
            } catch {
                Log.commands.error("\(descriptor.id.rawValue, privacy: .public) failed from the menu: \(String(describing: error), privacy: .public)")
            }
        }
    }
}
