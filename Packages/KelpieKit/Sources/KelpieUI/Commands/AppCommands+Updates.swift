import KelpieCore

extension AppCommands {
    static func registerUpdates(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.checkForUpdates) { arguments in
            try arguments.rejectUnknown()
            try await window.checkForUpdates()
        }
        registry.register(.restartToUpdate) { arguments in
            try arguments.rejectUnknown()
            try window.restartToUpdate()
        }
    }
}
