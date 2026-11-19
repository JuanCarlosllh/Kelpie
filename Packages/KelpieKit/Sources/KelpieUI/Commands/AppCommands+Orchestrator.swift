import Foundation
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
        registry.register(answering: .showWorker) { arguments in
            try .workerDetails(window.workerDetails(WorkerTarget(arguments: arguments)))
        }
        registry.register(.sendToWorker) { arguments in
            try await window.send(arguments["text"] ?? "", to: WorkerTarget(arguments: arguments, allowing: "text"))
        }
        registry.register(.interruptWorker) { arguments in
            try await window.interrupt(WorkerTarget(arguments: arguments))
        }
        registry.register(.stopWorker) { arguments in
            try await window.stop(WorkerTarget(arguments: arguments))
        }
        registry.register(.removeWorker) { arguments in
            try await window.removeWorker(WorkerTarget(arguments: arguments))
        }
        registry.register(.stepWorker) { arguments in
            try window.recordStep(WorkerStep(arguments: arguments))
        }
        registry.register(.approveWorker) { arguments in
            try window.askApproval(WorkerApprovalRequest(arguments: arguments))
        }
        registry.register(answering: .workerQuestions) { arguments in
            try arguments.rejectUnknown()
            return .workerQuestions(window.workerQuestions())
        }
        registry.register(.answerWorker) { arguments in
            try await window.answerWorker(WorkerAnswerRequest(arguments: arguments))
        }
        registerApprovalsAndWorkflows(in: registry, window: window)
        registerProjects(in: registry, window: window, settings: settings)
        registerStartForm(in: registry, window: window)
        registerActivity(in: registry, window: window)
        registry.register(.newOrchestratorSession) { arguments in
            var rest = arguments
            let force = try rest.takeFlag("force")
            try rest.rejectUnknown()
            try await window.newOrchestratorSession(force: force)
        }
    }

    private static func registerActivity(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.sendToOrchestrator) { arguments in
            try arguments.rejectUnknown(allowing: "text")
            try window.sendToOrchestrator(arguments["text"] ?? "")
        }
        registry.register(.interruptOrchestrator) { arguments in
            try arguments.rejectUnknown()
            try window.interruptOrchestrator()
        }
        registry.register(.compactOrchestrator) { arguments in
            try arguments.rejectUnknown(allowing: "focus")
            try window.compactOrchestrator(focus: arguments["focus"] ?? "")
        }
        registry.register(.showOrchestratorView) { arguments in
            try arguments.rejectUnknown(allowing: "view")
            guard let view = arguments["view"].flatMap(OrchestratorView.init(rawValue:)) else {
                throw CommandError.invalidArguments("view must be conversation or terminal")
            }
            window.showOrchestratorView(view)
        }
        registry.register(.previewWorker) { arguments in
            try window.preview(PreviewRequest(arguments: arguments))
        }
        registry.register(answering: .showActivity) { arguments in
            guard arguments["terminal"] != nil else {
                try arguments.rejectUnknown()
                return .activity(window.orchestration?.activity ?? [])
            }
            return try .activity(window.ownedWorker(WorkerTarget(arguments: arguments).terminal).0.activity ?? [])
        }
    }

    private static func registerProjects(in registry: CommandRegistry, window: MainWindow, settings: SettingsWindow) {
        registry.register(answering: .listProjects) { arguments in
            try arguments.rejectUnknown()
            return try await .projects(window.projectListings())
        }
        registry.register(.requestClone) { arguments in
            try window.requestClone(CloneRequest(arguments: arguments))
        }
        registry.register(answering: .cloneProject) { arguments in
            try arguments.rejectUnknown(allowing: "url")
            let folder = ProjectsFolder.path(values: settings.model.values, home: NSHomeDirectory())
            return try await .projects([window.cloneProject(CloneRequest.url(in: arguments), into: folder)])
        }
        registry.register(.refuseClone) { arguments in
            try arguments.rejectUnknown(allowing: "url")
            try window.refuseClone(CloneRequest.url(in: arguments))
        }
    }

    private static func registerApprovalsAndWorkflows(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.grantApproval) { arguments in
            try window.decide(ApprovalDecision(arguments: arguments, granted: true))
        }
        registry.register(.refuseApproval) { arguments in
            try window.decide(ApprovalDecision(arguments: arguments, granted: false))
        }
        registry.register(answering: .listWorkflows) { arguments in
            try arguments.rejectUnknown()
            return try .workflows(window.workflows())
        }
        registry.register(answering: .listAgents) { arguments in
            try arguments.rejectUnknown()
            return .agents(window.agentListings())
        }
        registry.register(.showWorkflows) { arguments in
            try arguments.rejectUnknown()
            try window.showWorkflowsFolder()
        }
    }

    private static func registerStartForm(in registry: CommandRegistry, window: MainWindow) {
        registry.register(answering: .handOverWorker) { [weak registry] arguments in
            let handover = try WorkerHandover(arguments: arguments, orchestratorIsRunning: window.hasOrchestratorAgent())
            guard case let .worker(worker)? = try await registry?.run(CommandDescriptor.startWorker.id, arguments: arguments) else {
                throw WorkerError.noOrchestrator
            }
            window.handOver(worker, handover)
            return .worker(worker)
        }
        registry.register(.showWorkerForm) { arguments in
            try arguments.rejectUnknown()
            try await window.showWorkerForm()
        }
    }
}
