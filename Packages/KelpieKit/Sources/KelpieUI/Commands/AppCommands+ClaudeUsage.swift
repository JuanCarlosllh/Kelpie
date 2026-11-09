import KelpieCore

extension AppCommands {
    static func registerClaudeUsage(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.showClaudeUsage) { arguments in
            try window.showClaudeUsage(UsageTab.target(in: arguments))
        }
        registry.register(.refreshClaudeUsage) { arguments in
            try arguments.rejectUnknown()
            await window.refreshClaudeUsage()
        }
    }
}
