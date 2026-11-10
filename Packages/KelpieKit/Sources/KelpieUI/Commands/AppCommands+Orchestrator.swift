import KelpieCore

extension AppCommands {
    static func registerOrchestrator(in registry: CommandRegistry, window: MainWindow, settings: SettingsWindow) {
        registry.register(answering: .startWorker) { arguments in
            let request = try WorkerStartRequest(arguments: arguments)
            return try await .worker(window.startWorker(request, cap: WorkerCap(values: settings.model.values).limit))
        }
        registry.register(answering: .listWorkers) { arguments in
            try arguments.rejectUnknown()
            return .workers(window.workerSnapshots())
        }
        registry.register(.newOrchestratorSession) { arguments in
            var rest = arguments
            let force = try rest.takeFlag("force")
            try rest.rejectUnknown()
            try await window.newOrchestratorSession(force: force)
        }
    }
}
