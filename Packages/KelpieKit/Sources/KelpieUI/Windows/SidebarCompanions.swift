import KelpieCore
import SwiftUI

struct CompanionLine: Identifiable, Equatable {
    let home: Space
    let homeFolder: String
    let folder: String
    /// Nil for a checkout that no project holds.
    let space: Space?
    let project: String
    let color: ProjectColor?
    let checkout: String?
    let pullRequest: PullRequest?
    let edited: Date

    var id: String {
        folder
    }

    var title: String {
        [project, checkout].compactMap(\.self).joined(separator: " ")
    }
}

struct CompanionHome: Equatable {
    let space: Space
    let title: String
}

extension WorkspaceModel {
    func isCompanionFoldOpen(of home: Space) -> Bool {
        guard let folder = companions[home]?.first?.homeFolder else { return false }
        return !closedCompanions.contains(folder)
    }

    func toggleCompanions(_ home: Space) {
        guard let folder = companions[home]?.first?.homeFolder else { return }
        if closedCompanions.remove(folder) == nil { closedCompanions.insert(folder) }
        window?.saveLayout()
    }

    /// A companion outside every project has no row to select, so a click offers to add its project.
    func openCompanion(_ line: CompanionLine) {
        guard let space = line.space else { return window?.offerProject(at: line.folder) ?? () }
        sidebarHasFocus = false
        run(.selectSpace, ["space": space.argument])
    }

    func unlink(_ line: CompanionLine) {
        run(.unlinkCompanion, ["folder": line.folder, "space": line.home.argument])
    }

    func unlinkHomes(of space: Space) {
        guard let folder = window?.workspace.folder(of: space) else { return }
        run(.unlinkCompanion, ["folder": folder])
    }
}

extension MainWindow {
    func offerProject(at folder: String) {
        let name = (folder as NSString).lastPathComponent
        let text = CloseText(
            message: "Add “\(name)” as a project?",
            details: "An agent edits files in \(folder), which no project in Kelpie holds.",
            button: CommandDescriptor.addProject.title.replacingOccurrences(of: "…", with: ""),
        )
        Task {
            guard await CloseAlert.confirm(text, in: window) else { return }
            run(.addProject, ["path": folder])
        }
    }
}

/// The checkouts where agents of this space also edit, below its agents. It folds like the agent list.
struct CompanionList: View {
    let model: WorkspaceModel
    let home: Space
    let lines: [CompanionLine]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isOpen = model.isCompanionFoldOpen(of: home)
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 2) {
                header(isOpen: isOpen)
                if isOpen {
                    ForEach(lines) { line in CompanionLineView(line: line, now: context.date, model: model) }
                }
            }
        }
        .font(.callout)
        .accessibilityHidden(true)
    }

    private func header(isOpen: Bool) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { model.toggleCompanions(home) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "link")
                    .imageScale(.small)
                Text(lines.count == 1 ? "1 companion" : "\(lines.count) companions")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .imageScale(.small)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
            .foregroundStyle(.secondary)
            .frame(minHeight: 20)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight(spread: 2)
        .help(isOpen ? "Hide Companions" : "Show Companions")
    }
}

private struct CompanionLineView: View {
    let line: CompanionLine
    let now: Date
    let model: WorkspaceModel

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: line.space == nil ? "folder" : line.color == nil ? "folder" : "folder.fill")
                .foregroundStyle(line.color.map { AnyShapeStyle(Color(nsColor: $0.nsColor)) } ?? AnyShapeStyle(.secondary))
                .frame(width: 14)
            SearchHighlightedText(line.project)
                .lineLimit(1)
            if let checkout = line.checkout {
                SearchHighlightedText(checkout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            if let pullRequest = line.pullRequest, let space = line.space {
                PullRequestBadge(pullRequest: pullRequest, space: space, model: model)
            }
            Text(AgentLine.age(from: line.edited, to: now))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(minHeight: 20)
        .contentShape(.rect)
        .hoverHighlight(spread: 2)
        .onTapGesture { model.openCompanion(line) }
        .contextMenu {
            if line.space == nil { Button("Add Project…") { model.openCompanion(line) } }
            Button(CommandDescriptor.unlinkCompanion.title) { model.unlink(line) }
        }
        .help(line.space == nil ? "\(line.folder)\nNo project holds this folder." : line.folder)
    }
}

/// On a companion's own row: agents of other spaces edit here.
struct CompanionMark: View {
    let homes: [CompanionHome]

    var body: some View {
        Image(systemName: "link")
            .imageScale(.small)
            .foregroundStyle(.secondary)
            .help("Agents of \(homes.map(\.title).formatted(.list(type: .and))) edit files here")
            .accessibilityLabel("Companion of \(homes.map(\.title).formatted(.list(type: .and)))")
    }
}

/// Go to each home, then let all of them go. The row's menu and VoiceOver offer the same buttons.
struct CompanionHomeButtons: View {
    let space: Space?
    let model: WorkspaceModel

    var body: some View {
        if let space, let homes = model.companionHomes[space], !homes.isEmpty {
            Divider()
            ForEach(homes, id: \.space) { home in
                Button("Go to \(home.title)") { model.run(.selectSpace, ["space": home.space.argument]) }
            }
            Button(CommandDescriptor.unlinkCompanion.title) { model.unlinkHomes(of: space) }
        }
    }
}

/// The hidden lines of the companion fold, offered to VoiceOver as actions of the home row.
struct CompanionActions: View {
    let model: WorkspaceModel
    let space: Space?

    var body: some View {
        ForEach(space.flatMap { model.companions[$0] } ?? []) { line in
            Button("Show companion \(line.title)") { model.openCompanion(line) }
        }
    }
}
