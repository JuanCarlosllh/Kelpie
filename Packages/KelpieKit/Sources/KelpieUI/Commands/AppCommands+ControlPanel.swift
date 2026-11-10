import KelpieCore

extension AppCommands {
    static func registerControlPanel(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.showControlPanel) { arguments in
            try arguments.rejectUnknown()
            window.showControlPanel()
        }
        registry.register(.filterControlPanel) { arguments in
            try window.filterControlPanel(ControlPanelFilterRequest(arguments: arguments))
        }
        registry.register(.answerAgent) { arguments in
            try window.answerAgent(AgentAnswerRequest(arguments: arguments))
        }
        registry.register(.groupControlPanel) { arguments in
            try window.groupControlPanel(ControlPanelLanesRequest(arguments: arguments).lanes)
        }
    }
}
