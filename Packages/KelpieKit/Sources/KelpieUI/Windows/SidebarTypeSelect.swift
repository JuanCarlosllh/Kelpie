import Foundation
import KelpieCore

extension SidebarStop {
    /// One letter moves past the selection, as a source list's type-select does, and more letters may keep it.
    static func typed(_ letters: String, from selected: Space, in rows: [SidebarRow]) -> Space? {
        let stops = SidebarRow.stops(in: rows)
        let titles = Dictionary(rows.map { ($0.id, $0.typeSelectTitles) }) { first, _ in first }
            .merging([(SidebarRow.orchestratorID, ["Orchestrator"]), (SidebarRow.scratchpadID, ["Scratchpad"])]) { first, _ in first }
        let start = stops.firstIndex { $0.space == selected } ?? stops.count - 1
        let after = letters.count == 1 ? start + 1 : start
        let order = stops[min(after, stops.count)...] + stops[..<min(after, stops.count)]
        return order.first { stop in
            titles[stop.id, default: []].contains { $0.range(of: letters, options: [.caseInsensitive, .anchored, .diacriticInsensitive]) != nil }
        }?.space
    }
}

extension SidebarRow {
    /// A base row shows its branch under the project's name, so both select it.
    var typeSelectTitles: [String] {
        switch self {
        case let .project(project, _), let .header(project, _, _): [project.name]
        case let .base(project, label, _, _): [label, project.name]
        case let .worktree(row): [row.name]
        case .detached, .group: []
        }
    }
}

/// The letters typed into the sidebar within a second of each other.
@MainActor
final class TypeSelectBuffer {
    private static let pause: TimeInterval = 1
    private var letters = ""
    private var last = Date.distantPast

    func add(_ characters: String, at now: Date = Date()) -> String {
        if now.timeIntervalSince(last) > Self.pause { letters = "" }
        last = now
        letters += characters
        return letters
    }
}
