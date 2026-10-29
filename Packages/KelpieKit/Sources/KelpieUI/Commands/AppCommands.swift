import AppKit
import KelpieCore

@MainActor
public enum AppCommands {
    public static func register(in registry: CommandRegistry, windows: MainWindows) {
        registry.register(.newWindow) { _ in windows.open() }
        registry.register(.closeWindow) { arguments in
            if let unknown = arguments.keys.sorted().first(where: { $0 != "window" }) {
                throw CommandError.invalidArguments("unknown argument \(unknown)")
            }
            guard let value = arguments["window"] else { return try windows.close(window: nil) }
            guard let number = Int(value) else { throw CommandError.invalidArguments("window must be a window number from kelpie state") }
            try windows.close(window: number)
        }
        registry.register(.newTerminal) { arguments in
            let launch = try TerminalLaunch(arguments: arguments, home: NSHomeDirectory(), folder: NSHomeDirectory())
            _ = try await windows.open(launch)
        }
        registry.register(.closeTerminal) { arguments in
            try windows.close(TerminalID.target(in: arguments))
        }
        registry.register(.quit) { _ in
            // Deferred so the control reply for app.quit is written before the quit drain starts.
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
