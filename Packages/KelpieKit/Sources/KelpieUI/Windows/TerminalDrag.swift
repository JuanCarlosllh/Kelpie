import AppKit
import KelpieCore
import UniformTypeIdentifiers

/// The payload of a tab drag. It holds the process ID, so a tab from another Kelpie moves nothing here.
struct TerminalDrag: Codable, Equatable {
    static let type = UTType(exportedAs: "dev.kelpie.terminal")
    static let pasteboardType = NSPasteboard.PasteboardType(type.identifier)

    let pid: Int32
    let terminal: TerminalID

    init(terminal: TerminalID, pid: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.pid = pid
        self.terminal = terminal
    }

    var data: Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    var provider: NSItemProvider {
        let provider = NSItemProvider()
        let data = data
        provider.registerDataRepresentation(forTypeIdentifier: Self.type.identifier, visibility: .all) { completion in
            completion(data, nil)
            return nil
        }
        return provider
    }

    static func terminal(in data: Data?, pid: Int32 = ProcessInfo.processInfo.processIdentifier) -> TerminalID? {
        guard let data, let drag = try? JSONDecoder().decode(Self.self, from: data), drag.pid == pid else { return nil }
        return drag.terminal
    }

    /// Converts a slot in the tab list as shown into an index counted without the dragged tab.
    static func index(slot: Int, dragging terminal: TerminalID, in tabs: [TerminalID]) -> Int {
        guard let source = tabs.firstIndex(of: terminal), source < slot else { return slot }
        return slot - 1
    }
}
