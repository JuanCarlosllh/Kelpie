import AppKit
import KelpieCore
import SwiftUI

/// What the Branch field shows below itself, and where its keys and clicks go.
struct BranchSuggestionList {
    let branches: [ListedBranch]
    let highlighted: Int?
    let onMove: (Int) -> Bool
    let onPick: (ListedBranch) -> Void
}

@MainActor
final class BranchSuggestionPanel {
    private let panel = SuggestionPanel<BranchSuggestionRows>(label: "Branch suggestions")

    func show(_ list: BranchSuggestionList, below field: NSView) {
        panel.show(BranchSuggestionRows(list: list), count: list.branches.count, announcement: Self.announcement(of: list), below: field)
    }

    func hide() {
        panel.hide()
    }

    private static func announcement(of list: BranchSuggestionList) -> String? {
        guard let index = list.highlighted, list.branches.indices.contains(index) else { return nil }
        return "\(list.branches[index].spoken), \(index + 1) of \(list.branches.count)"
    }
}

private struct BranchSuggestionRows: View {
    let list: BranchSuggestionList

    var body: some View {
        SuggestionListBox(ids: list.branches.map(\.name), highlighted: list.highlighted, label: "Branch suggestions") { index in
            row(list.branches[index], isHighlighted: index == list.highlighted)
        }
    }

    private func row(_ branch: ListedBranch, isHighlighted: Bool) -> some View {
        let secondary: Color = isHighlighted ? .white : .secondary
        return Button { list.onPick(branch) } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch").foregroundStyle(secondary).frame(width: 16).accessibilityHidden(true)
                Text(verbatim: branch.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                if let worktree = branch.worktreeName {
                    Text("In \(worktree)").font(.callout).foregroundStyle(secondary).lineLimit(1).truncationMode(.middle)
                }
                Text(branch.location.title).font(.callout).foregroundStyle(secondary).lineLimit(1)
            }
            .foregroundStyle(isHighlighted ? .white : .primary)
            .opacity(branch.checkout == nil ? 1 : 0.5)
            .padding(.horizontal, 6)
            .frame(height: SuggestionMetrics.rowHeight)
            .contentShape(Rectangle())
            .background(isHighlighted ? Color(nsColor: .selectedContentBackgroundColor) : .clear, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .disabled(branch.checkout != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: branch.spoken))
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }
}

private extension ListedBranch {
    var spoken: String {
        let place = "\(name), \(location.title)"
        return worktreeName.map { "\(place), unavailable, checked out in \($0)" } ?? place
    }
}

private extension ListedBranch.Location {
    var title: String {
        switch self {
        case .local: "Local"
        case .origin: "Origin"
        case .both: "Local and origin"
        }
    }
}
