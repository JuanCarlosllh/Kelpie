import KelpieCore
import SwiftUI

extension EnvironmentValues {
    @Entry var sidebarSearch: SidebarSearch?
}

extension SidebarRow {
    /// A project or group stays while one of its spaces matches, and a space matches on its project's name too.
    @MainActor
    static func searched(_ rows: [SidebarRow], by search: SidebarSearch, in model: WorkspaceModel) -> [SidebarRow] {
        let isTree = model.groupBy == .project
        let matches = { (row: SidebarRow) in search.matches(model.searchTexts(of: row)) }
        var output: [SidebarRow] = []
        var parent: SidebarRow?
        var children: [SidebarRow] = []
        func flush() {
            output += kept(parent, children: children, matches: matches)
            children = []
        }
        for row in rows {
            if isTree ? !row.isChild : row.isGroup {
                flush()
                parent = row
            } else {
                children.append(row)
            }
        }
        flush()
        return output
    }

    private static func kept(_ parent: SidebarRow?, children: [SidebarRow], matches: (SidebarRow) -> Bool) -> [SidebarRow] {
        let shown = keptChildren(children, matches: matches)
        switch parent {
        case nil:
            return shown
        case .project:
            return parent.map(matches) == true ? [parent].compactMap(\.self) : []
        case let .header(project, _, isBusy):
            return shown.isEmpty ? [] : [.header(project, isExpanded: true, isBusy: isBusy)] + shown
        case let .group(group, _):
            return shown.isEmpty ? [] : [.group(group, count: shown.count)] + shown
        case .base, .worktree, .detached:
            return []
        }
    }

    /// The Detached row stays open and counts only its matching worktrees.
    private static func keptChildren(_ children: [SidebarRow], matches: (SidebarRow) -> Bool) -> [SidebarRow] {
        let kept = children.filter { $0.space != nil && matches($0) }
        guard case let .detached(project, _, _)? = children.first(where: \.isDetachedRow) else { return kept }
        let detached = kept.filter(\.isDetachedWorktree)
        let branches = kept.filter { !$0.isDetachedWorktree }
        guard !detached.isEmpty else { return branches }
        let paths = detached.filter { !$0.isDeleting }.compactMap(\.space?.worktreePath)
        return branches + [.detached(project, paths: paths, isExpanded: true)] + detached
    }

    private var isDetachedRow: Bool {
        if case .detached = self { true } else { false }
    }
}

/// Matched words take the system's find highlight, as Mail and Finder show their search results.
struct SearchHighlightedText: View {
    let text: String
    @Environment(\.sidebarSearch) private var search

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(highlighted)
    }

    private var highlighted: AttributedString {
        var attributed = AttributedString(text)
        for range in search?.ranges(in: text) ?? [] {
            guard let marked = Range(range, in: attributed) else { continue }
            attributed[marked].backgroundColor = Color(nsColor: .findHighlightColor)
            attributed[marked].foregroundColor = .black
        }
        return attributed
    }
}
