import Foundation
import KelpieCore

enum Output {
    static func print(_ value: some Encodable) {
        FileHandle.standardOutput.write(line(value))
    }

    static func fail(_ failure: CLIFailure) -> Never {
        FileHandle.standardError.write(line(["error": failure]))
        exit(failure.status.rawValue)
    }

    private static func line(_ value: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var data = (try? encoder.encode(value)) ?? Data(#"{"error":{"kind":"encoding"}}"#.utf8)
        data.append(0x0A)
        return data
    }
}

extension CommandOutput {
    /// The value alone, so `kelpie invoke worker.list` prints what `kelpie worker list` prints.
    var payload: any Encodable {
        switch self {
        case let .worker(worker): worker
        case let .workers(workers): workers
        case let .workerDetails(details): details
        case let .workerQuestions(questions): questions
        case let .activity(entries): entries
        case let .workflows(workflows): workflows
        case let .agents(agents): agents
        case let .projects(projects): projects
        case let .path(path): ["path": path]
        case let .paths(paths): ["paths": paths]
        case let .createdWorktree(created): created
        }
    }
}
