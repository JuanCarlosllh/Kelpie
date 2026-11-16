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

/// A child panel that never takes the keys, so the field keeps typing while the list shows, as a combo box does.
@MainActor
final class IssueSuggestionPanel {
    static let rowHeight: CGFloat = 26
    static let visibleRows = 8

    private var panel: CardPanel?
    private var hosting: SuggestionHostingView?
    private var announced: String?

    func show(_ list: IssueSuggestionList, below field: NSView) {
        guard let parent = field.window, !list.suggestions.isEmpty else { return hide() }
        let rows = IssueSuggestionRows(list: list)
        let hosting = hosting ?? SuggestionHostingView(rootView: rows)
        hosting.rootView = rows
        let panel = panel ?? makePanel(hosting: hosting)
        let anchor = parent.convertToScreen(field.convert(field.bounds, to: nil))
        let height = CGFloat(min(list.suggestions.count, Self.visibleRows)) * Self.rowHeight + 8
        panel.setFrame(CGRect(x: anchor.minX, y: anchor.minY - height - 4, width: max(anchor.width, 360), height: height), display: true)
        if panel.parent !== parent {
            panel.parent?.removeChildWindow(panel)
            parent.addChildWindow(panel, ordered: .above)
        }
        announce(list)
    }

    func hide() {
        announced = nil
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    /// The panel sits outside VoiceOver's focus, so the highlighted issue is read out as the arrows move.
    private func announce(_ list: IssueSuggestionList) {
        guard let index = list.highlighted, list.suggestions.indices.contains(index) else { return }
        let issue = list.suggestions[index].issue
        let text = "\(issue.key), \(issue.title), \(issue.status.name), \(index + 1) of \(list.suggestions.count)"
        guard text != announced else { return }
        announced = text
        AccessibilityNotification.Announcement(text).post()
    }

    private func makePanel(hosting: SuggestionHostingView) -> CardPanel {
        let panel = CardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.contentView = hosting
        panel.setAccessibilityLabel("Issue suggestions")
        self.hosting = hosting
        self.panel = panel
        return panel
    }
}

/// The panel is never key, so the first click must reach the row instead of activating the window.
private final class SuggestionHostingView: NSHostingView<IssueSuggestionRows> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }
}

private struct IssueSuggestionRows: View {
    let list: IssueSuggestionList

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(list.suggestions.enumerated()), id: \.element.id) { index, suggestion in
                        row(suggestion, isHighlighted: index == list.highlighted).id(suggestion.id)
                    }
                }
                .padding(4)
            }
            .onChange(of: list.highlighted, initial: true) { _, index in
                guard let index, list.suggestions.indices.contains(index) else { return }
                proxy.scrollTo(list.suggestions[index].id)
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Issue suggestions")
    }

    private func row(_ suggestion: IssueSuggestion, isHighlighted: Bool) -> some View {
        let issue = suggestion.issue
        return Button { list.onPick(suggestion) } label: {
            HStack(spacing: 6) {
                typeIcon(issue).frame(width: 16, height: 16)
                Text(verbatim: issue.key).monospacedDigit().foregroundStyle(isHighlighted ? .white : .secondary)
                Text(verbatim: issue.title).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 8)
                Text(verbatim: issue.status.name).font(.callout).foregroundStyle(isHighlighted ? .white : .secondary).lineLimit(1)
            }
            .foregroundStyle(isHighlighted ? .white : .primary)
            .padding(.horizontal, 6)
            .frame(height: IssueSuggestionPanel.rowHeight)
            .contentShape(Rectangle())
            .background(isHighlighted ? Color(nsColor: .selectedContentBackgroundColor) : .clear, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(issue.key), \(issue.title), \(issue.status.name)"))
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    @ViewBuilder private func typeIcon(_ issue: IssueSummary) -> some View {
        if let image = issue.typeIcon.flatMap(list.icon) {
            Image(nsImage: image).resizable().scaledToFit().accessibilityHidden(true)
        } else {
            Image(systemName: "ticket").foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}
