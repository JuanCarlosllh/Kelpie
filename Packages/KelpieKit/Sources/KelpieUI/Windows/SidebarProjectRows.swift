import AppKit
import KelpieCore
import SwiftUI

extension ProjectColor {
    var nsColor: NSColor {
        switch self {
        case .red: .systemRed
        case .orange: .systemOrange
        case .yellow: .systemYellow
        case .green: .systemGreen
        case .teal: .systemTeal
        case .blue: .systemBlue
        case .indigo: .systemIndigo
        case .purple: .systemPurple
        case .pink: .systemPink
        }
    }

    /// A menu draws a SwiftUI shape as a template, so the swatch is an image that keeps its colour.
    var swatch: NSImage {
        let color = nsColor
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}

extension WorkspaceModel {
    func setColor(_ color: ProjectColor?, of project: ProjectID) {
        run(.setProjectColor, ["project": String(project.rawValue), "color": color?.rawValue ?? ProjectColorRequest.noColor])
    }
}

/// A child row in the tree sits right of its project's rail, which runs under the centre of the project folder.
struct ProjectRailSlot: ViewModifier {
    static let inset = 22.0
    private static let railX = 16.0

    let rail: ProjectRail?
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if let rail {
            content
                .padding(.leading, Self.inset)
                .background(alignment: .leading) {
                    Rectangle()
                        .fill(color(rail.color))
                        .frame(width: 2)
                        .padding(.leading, Self.railX)
                }
        } else {
            content
        }
    }

    private func color(_ color: ProjectColor?) -> Color {
        let opacity = contrast == .increased ? 1 : 0.6
        return color.map { Color(nsColor: $0.nsColor).opacity(opacity) } ?? Color.secondary.opacity(opacity / 2)
    }
}

/// The project's folder, filled in its colour when it has one. A click selects the row, and the row's menu sets the colour.
struct ProjectFolderIcon: View {
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        Image(systemName: project.color == nil ? "folder" : "folder.fill")
            .foregroundStyle(tint)
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }

    private var tint: AnyShapeStyle {
        project.color.map { AnyShapeStyle(Color(nsColor: $0.nsColor)) } ?? AnyShapeStyle(.primary)
    }
}

/// The context menu entry, a submenu with a check on the current colour. Only the tree shows the colour.
struct ProjectColorMenu: View {
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        if model.groupBy == .project {
            Picker(CommandDescriptor.setProjectColor.title, selection: Binding(get: { project.color }, set: { model.setColor($0, of: project.id) })) {
                Text("None").tag(ProjectColor?.none)
                Divider()
                ForEach(ProjectColor.allCases, id: \.self) { color in
                    Label { Text(color.title) } icon: { Image(nsImage: color.swatch) }
                        .tag(Optional(color))
                }
            }
            Divider()
        }
    }
}

struct SidebarProjectRow: View {
    let project: Project
    let isMissing: Bool
    let isBold: Bool
    let model: WorkspaceModel

    var body: some View {
        Label {
            SearchHighlightedText(project.name)
        } icon: {
            if isMissing {
                Image(systemName: "exclamationmark.triangle")
            } else if isBold {
                ProjectFolderIcon(project: project, model: model)
            } else {
                Image(systemName: "folder")
            }
        }
        .bold(isBold)
        .foregroundStyle(isMissing ? .secondary : .primary)
        .help(isMissing ? "The folder of this project is missing." : project.folder)
    }
}

struct ProjectHeader: View {
    let project: Project
    let isExpanded: Bool
    let isBusy: Bool
    let model: WorkspaceModel
    let toggle: () -> Void
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSearch) private var search

    var body: some View {
        HStack(spacing: 6) {
            Label {
                SearchHighlightedText(project.name)
            } icon: {
                ProjectFolderIcon(project: project, model: model)
            }
            .bold()
            .help(project.folder)
            if isHovered || isBusy {
                Spacer()
                HStack(spacing: 12) {
                    if isHovered, search == nil {
                        Button(action: toggle) {
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isExpanded)
                        }
                        .buttonStyle(.borderless)
                        .hoverHighlight()
                        .help(isExpanded ? "Hide Worktrees" : "Show Worktrees")
                        .accessibilityHidden(true)
                    }
                    if isBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button(CommandDescriptor.createWorktree.title, systemImage: "plus.circle") {
                            model.createWorktree(in: project.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .hoverHighlight()
                        .help(CommandDescriptor.createWorktree.title)
                        .accessibilityHidden(true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: isHovered)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}
