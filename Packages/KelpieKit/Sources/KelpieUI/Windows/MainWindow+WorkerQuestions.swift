import Foundation
import KelpieCore

extension MainWindow {
    func workerQuestions() -> [WorkerQuestion] {
        (orchestration?.roster.workers ?? []).compactMap { worker in
            workspace.terminal(holding: worker.session).flatMap { WorkerQuestion(agents.live[$0], of: $0) }
        }
    }

    /// The first answer wins: the host drops this one when the user answered first, so it never types into the next prompt.
    func answerWorker(_ request: WorkerAnswerRequest) async throws {
        let (_, session) = try ownedWorker(request.terminal)
        let status = agents.live[request.terminal]
        let choices = try request.choices(in: status)
        guard let status else { return }
        try answer(status, choices, option: request.option, session: session, of: request.terminal)
        let after = await agentChange(of: request.terminal, from: status)
        guard after != status else { throw WorkerError.notTaken(request.terminal, after?.state) }
        orchestration?.note(session, .answered(option: request.option, at: Date()))
        Log.orchestrator.info("the orchestrator answered the question of terminal \(request.terminal.rawValue, privacy: .public)")
    }
}
