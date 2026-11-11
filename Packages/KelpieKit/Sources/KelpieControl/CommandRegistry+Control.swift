import KelpieCore

extension CommandRegistry {
    /// The one path from a socket request to a command, shared by the main socket and the orchestrator's.
    func respond(invoking id: CommandID, arguments: [String: String]) async -> ControlResponse {
        do {
            let output = try await run(id, arguments: arguments)
            Log.commands.info("ran \(id.rawValue, privacy: .public)")
            return output.map { .answered(id: id, output: $0) } ?? .invoked(id: id)
        } catch CommandError.unknown {
            return .failure(reason: .unknownCommand(id: id))
        } catch let CommandError.invalidArguments(reason) {
            return .failure(reason: .invalidArguments(reason: reason))
        } catch let error as TerminalError {
            return .failure(reason: ControlFailure(error))
        } catch {
            Log.commands.error("\(id.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return .failure(reason: .commandFailed(reason: String(describing: error)))
        }
    }
}
