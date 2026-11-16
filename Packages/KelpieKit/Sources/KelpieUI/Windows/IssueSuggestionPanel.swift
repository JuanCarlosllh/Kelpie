import AppKit
import KelpieCore
import SwiftUI

/// What the Smart field shows below itself, and where its keys and clicks go.
struct IssueSuggestionList {
    let suggestions: [IssueSuggestion]
    let highlighted: Int?
    let icon: (URL) -> NSImage?
    let onMove: (Int) -> Bool
    let onPick: (IssueSuggestion) -> Void
}

@MainActor
final class IssueSuggestionPanel {
    private let panel = SuggestionPanel<IssueSuggestionRows>(label: "Issue suggestions")

    func show(_ list: IssueSuggestionList, below field: NSView) {
        panel.show(IssueSuggestionRows(list: list), items: list.suggestions, highlighted: list.highlighted, spoken: \.spoken, below: field)
    }

    func hide() {
        panel.hide()
    }
}

private struct IssueSuggestionRows: View {
    let list: IssueSuggestionList

    var body: some View {
        SuggestionListBox(ids: list.suggestions.map(\.id), highlighted: list.highlighted, label: "Issue suggestions") { index in
            row(list.suggestions[index], isHighlighted: index == list.highlighted)
        }
    }

    private func row(_ suggestion: IssueSuggestion, isHighlighted: Bool) -> some View {
        let issue = suggestion.issue
        return SuggestionRow(isHighlighted: isHighlighted, spoken: suggestion.spoken) { list.onPick(suggestion) } label: {
            HStack(spacing: 6) {
                typeIcon(issue).frame(width: 16, height: 16)
                Text(verbatim: issue.key).monospacedDigit().foregroundStyle(isHighlighted ? .white : .secondary)
                Text(verbatim: issue.title).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 8)
                Text(verbatim: issue.status.name).font(.callout).foregroundStyle(isHighlighted ? .white : .secondary).lineLimit(1)
            }
        }
    }

    @ViewBuilder private func typeIcon(_ issue: IssueSummary) -> some View {
        if let image = issue.typeIcon.flatMap(list.icon) {
            Image(nsImage: image).resizable().scaledToFit().accessibilityHidden(true)
        } else {
            Image(systemName: "ticket").foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}

private extension IssueSuggestion {
    var spoken: String {
        "\(issue.key), \(issue.title), \(issue.status.name)"
    }
}
