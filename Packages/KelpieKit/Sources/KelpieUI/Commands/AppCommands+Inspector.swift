import KelpieCore

extension AppCommands {
    static func registerInspector(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.toggleInspector) { arguments in
            try arguments.rejectUnknown()
            window.toggleInspector()
        }
        registry.register(.selectInspectorSection) { arguments in
            try window.showInspector(InspectorSection.target(in: arguments))
        }
    }
}
