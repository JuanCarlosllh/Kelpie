import Foundation
import KelpieCore

extension AppCommands {
    static func registerConversations(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.newConversation) { arguments in
            _ = try await window.newConversation(in: PaneID.target(in: arguments))
        }
        registry.register(.showTabMode) { arguments in
            try arguments.rejectUnknown(allowing: "terminal", "view")
            guard let view = arguments["view"].flatMap(TabMode.init(rawValue:)) else {
                throw CommandError.invalidArguments("view must be conversation or terminal")
            }
            try window.show(view, of: terminal(in: arguments))
        }
        registry.register(.sendToConversation) { arguments in
            try arguments.rejectUnknown(allowing: "terminal", "text")
            try window.sendToConversation(arguments["text"] ?? "", in: terminal(in: arguments))
        }
        registry.register(.interruptConversation) { arguments in
            try window.interruptConversation(in: terminal(in: arguments))
        }
        registry.register(.compactConversation) { arguments in
            try arguments.rejectUnknown(allowing: "terminal", "focus")
            try window.compactConversation(in: terminal(in: arguments), focus: arguments["focus"] ?? "")
        }
    }

    private static func terminal(in arguments: [String: String]) throws(CommandError) -> TerminalID {
        guard let terminal = try TerminalID.target(in: arguments.filter { $0.key == "terminal" }) else {
            throw .invalidArguments("terminal is required")
        }
        return terminal
    }
}
