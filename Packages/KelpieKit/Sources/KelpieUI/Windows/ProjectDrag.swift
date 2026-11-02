import AppKit
import KelpieCore
import UniformTypeIdentifiers

/// The payload of a project drag. It holds the process ID, so a project from another Kelpie moves nothing here.
struct ProjectDrag: Codable, Equatable {
    static let type = UTType(exportedAs: "dev.kelpie.project")
    static let pasteboardType = NSPasteboard.PasteboardType(type.identifier)

    let pid: Int32
    let project: ProjectID

    init(project: ProjectID, pid: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.pid = pid
        self.project = project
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

    static func project(in data: Data?, pid: Int32 = ProcessInfo.processInfo.processIdentifier) -> ProjectID? {
        guard let data, let drag = try? JSONDecoder().decode(Self.self, from: data), drag.pid == pid else { return nil }
        return drag.project
    }

    /// Converts a slot between groups as shown into an index counted without the dragged project.
    static func index(slot: Int, dragging project: ProjectID, in projects: [ProjectID]) -> Int {
        guard let source = projects.firstIndex(of: project), source < slot else { return slot }
        return slot - 1
    }

    /// Each project row starts a group that runs to the bottom of its last measured child row.
    static func groups(of rows: [SidebarRow], frames: [String: CGRect]) -> [ClosedRange<CGFloat>] {
        var groups: [ClosedRange<CGFloat>] = []
        for row in rows {
            guard let frame = frames[row.id] else {
                if row.isChild { continue }
                return []
            }
            if row.isChild, let last = groups.popLast() {
                groups.append(last.lowerBound ... max(last.upperBound, frame.maxY))
            } else {
                groups.append(frame.minY ... frame.maxY)
            }
        }
        return groups
    }

    static func slot(at pointer: CGFloat, in groups: [ClosedRange<CGFloat>]) -> Int {
        groups.count { ($0.lowerBound + $0.upperBound) / 2 < pointer }
    }

    static func markerY(slot: Int, in groups: [ClosedRange<CGFloat>]) -> CGFloat? {
        guard let first = groups.first, let last = groups.last else { return nil }
        if slot <= 0 { return first.lowerBound }
        if slot >= groups.count { return last.upperBound }
        return (groups[slot - 1].upperBound + groups[slot].lowerBound) / 2
    }
}
