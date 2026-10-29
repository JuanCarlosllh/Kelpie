import AppKit
import KelpieCore

@MainActor
public enum AppCommands {
    public static func register(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.closeWindow) { arguments in
            try arguments.rejectUnknown(allowing: "window")
            guard let value = arguments["window"] else { return try window.close(window: nil) }
            guard let number = Int(value) else { throw CommandError.invalidArguments("window must be a window number from kelpie state") }
            try window.close(window: number)
        }
        registry.register(.newTerminal) { arguments in
            let launch = try TerminalLaunch(arguments: arguments, home: NSHomeDirectory(), folder: window.startFolder)
            _ = try await window.open(launch)
        }
        registry.register(.closeTerminal) { arguments in
            try window.close(TerminalID.target(in: arguments))
        }
        registry.register(.selectTerminal) { arguments in
            guard let id = try TerminalID.target(in: arguments) else { throw CommandError.invalidArguments("terminal is required") }
            try window.select(terminal: id)
        }
        registry.register(.addProject) { arguments in
            try window.addProject(folder: Folder.target(in: arguments, home: NSHomeDirectory()))
        }
        registry.register(.removeProject) { arguments in
            try window.removeProject(ProjectID.target(in: arguments))
        }
        registry.register(.selectSpace) { arguments in
            try window.select(Space.target(in: arguments))
        }
        registry.register(.quit) { _ in
            // Deferred so the control reply for app.quit is written before the quit drain starts.
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
