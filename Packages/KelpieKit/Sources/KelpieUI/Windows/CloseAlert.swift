import AppKit
import KelpieCore

struct CloseText: Equatable {
    let message: String
    let details: String
    let button: String
    var isDestructive = false

    static let websiteData = CloseText(
        message: "Clear the website data of every browser tab?",
        details: "Browser tabs share their cookies, caches and stored data, so every site signs you out.",
        button: "Clear", isDestructive: true,
    )

    static func extensionRemoval(_ name: String) -> CloseText {
        CloseText(message: "Remove the extension “\(name)”?", details: "Its settings and the data it stored go with it.", button: "Remove", isDestructive: true)
    }

    static func tab(_ title: String, _ risk: CloseRisk) -> CloseText {
        let details = switch risk {
        case let .program(name): "\(name) is running. Closing the tab stops it."
        case let .agent(kind, .running): "\(AgentLook(kind).name) is working. Closing the tab stops it."
        case let .agent(kind, .waiting): "\(AgentLook(kind).name) is waiting for your answer. Closing the tab stops it."
        case let .agent(kind, .idle), let .agent(kind, .done): "\(AgentLook(kind).name) is open. Closing the tab ends its session."
        }
        return CloseText(message: "Close the tab “\(title)”?", details: details, button: "Close")
    }

    static func otherTabs(_ running: [(title: String, risk: CloseRisk)]) -> CloseText {
        CloseText(message: "Close the other tabs?", details: listing(running, then: "Closing the tabs stops"), button: "Close Tabs")
    }

    static func project(_ name: String, _ running: [(title: String, risk: CloseRisk)]) -> CloseText {
        let details = listing(running, then: "Removing the project closes its terminals and stops")
        return CloseText(message: "Remove the project “\(name)”?", details: details, button: "Remove", isDestructive: true)
    }

    static func orchestratorSession(_ running: [(title: String, risk: CloseRisk)]) -> CloseText {
        let details = running.isEmpty
            ? "The conversation ends. The workers keep running."
            : listing(running, then: "The workers keep running. A new session stops")
        return CloseText(message: "Start a new orchestrator session?", details: details, button: "New Session")
    }

    static func name(of risk: CloseRisk) -> String {
        switch risk {
        case let .program(name): name
        case let .agent(kind, _): AgentLook(kind).name
        }
    }

    static func joined(_ names: [String]) -> String {
        names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    private static func listing(_ running: [(title: String, risk: CloseRisk)], then consequence: String) -> String {
        let lines = running.map { "\(name(of: $0.risk)) in “\($0.title)”" }
        return lines.joined(separator: "\n") + "\n\n\(consequence) \(running.count == 1 ? "it" : "them")."
    }
}

@MainActor
enum CloseAlert {
    static func confirm(_ text: CloseText, in window: NSWindow) async -> Bool {
        await alert(for: text).beginSheetModal(for: window) == .alertFirstButtonReturn
    }

    /// Return confirms what the user can start again. A destructive action gives Return to Cancel, so a reflex keypress loses nothing.
    static func alert(for text: CloseText) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = text.message
        alert.informativeText = text.details
        alert.alertStyle = .warning
        let confirm = alert.addButton(withTitle: text.button)
        let cancel = alert.addButton(withTitle: "Cancel")
        if text.isDestructive {
            confirm.hasDestructiveAction = true
            confirm.keyEquivalent = ""
            cancel.keyEquivalent = "\r"
        }
        return alert
    }
}
