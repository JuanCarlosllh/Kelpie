import Darwin
import Foundation
import KelpieAgents
import KelpieCore
import KelpieSession
import KelpieSessionHost

func usage() -> Never {
    FileHandle.standardError
        .write(Data("usage: kelpie-session host <folder> <id> <cols> <rows> [command] | attach <folder> <id> [command] | report <kind> [arguments]\n".utf8))
    exit(64)
}

let arguments = CommandLine.arguments
if arguments.count >= 2, arguments[1] == "report" {
    AgentReporter.startDeadline()
    let socket = ProcessInfo.processInfo.environment[AgentReporter.socketVariable] ?? ""
    let integration = arguments.count > 2 ? AgentIntegrations.integration(for: arguments[2]) : nil
    let input = socket.isEmpty || integration == nil ? nil : AgentReporter.readInput()
    let words = Array(arguments.dropFirst(3))
    let agent = words.first.flatMap(Int32.init).flatMap { ProcessArguments.of($0)?.arguments }
    let hook = input.map { AgentHook(arguments: words, input: $0, environment: ProcessInfo.processInfo.environment, agentArguments: agent) }
    if let integration, let hook, let report = integration.report(hook) {
        AgentReporter.send(report, to: socket)
    }
    exit(0)
}

guard arguments.count >= 4, let id = SessionID(rawValue: arguments[3]) else { usage() }
let folder = arguments[2]
switch arguments[1] {
case "host":
    guard arguments.count >= 6, arguments.count <= 7, let cols = UInt16(arguments[4]), let rows = UInt16(arguments[5]) else { usage() }
    let environment = ProcessInfo.processInfo.environment
    let options = SessionHostOptions(
        folder: folder,
        id: id,
        cols: cols,
        rows: rows,
        command: arguments.count == 7 ? arguments[6] : nil,
        shell: environment["SHELL"] ?? "/bin/zsh",
    )
    exit(SessionHost.run(options, environment: environment))
case "attach":
    guard arguments.count <= 5 else { usage() }
    let executable = Bundle.main.executablePath ?? arguments[0]
    exit(Relay.run(RelayOptions(folder: folder, id: id, command: arguments.count == 5 ? arguments[4] : nil, executable: executable)))
default:
    usage()
}
