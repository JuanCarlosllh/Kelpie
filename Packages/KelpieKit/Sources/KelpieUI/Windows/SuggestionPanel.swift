import AppKit
import SwiftUI

enum SuggestionMetrics {
    static let rowHeight: CGFloat = 26
    static let visibleRows = 8
}

/// A child panel that never takes the keys, so the field keeps typing while the list shows, as a combo box does.
@MainActor
final class SuggestionPanel<Rows: View> {
    private let label: String
    private var panel: CardPanel?
    private var hosting: SuggestionHostingView<Rows>?
    private var announced: String?

    init(label: String) {
        self.label = label
    }

    /// The panel sits outside VoiceOver's focus, so an announcement reads the highlighted row as the arrows move.
    func show<Item>(_ rows: Rows, items: [Item], highlighted: Int?, spoken: (Item) -> String, below field: NSView) {
        let count = items.count
        guard let parent = field.window, count > 0 else { return hide() }
        let hosting = hosting ?? SuggestionHostingView(rootView: rows)
        hosting.rootView = rows
        let panel = panel ?? makePanel(hosting: hosting)
        let anchor = parent.convertToScreen(field.convert(field.bounds, to: nil))
        let height = CGFloat(min(count, SuggestionMetrics.visibleRows)) * SuggestionMetrics.rowHeight + 8
        panel.setFrame(CGRect(x: anchor.minX, y: anchor.minY - height - 4, width: max(anchor.width, 360), height: height), display: true)
        if panel.parent !== parent {
            panel.parent?.removeChildWindow(panel)
            parent.addChildWindow(panel, ordered: .above)
        }
        let announcement = highlighted.flatMap { items.indices.contains($0) ? "\(spoken(items[$0])), \($0 + 1) of \(count)" : nil }
        if let announcement, announcement != announced {
            announced = announcement
            AccessibilityNotification.Announcement(announcement).post()
        }
    }

    func hide() {
        announced = nil
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    private func makePanel(hosting: SuggestionHostingView<Rows>) -> CardPanel {
        let panel = CardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.contentView = hosting
        panel.setAccessibilityLabel(label)
        self.hosting = hosting
        self.panel = panel
        return panel
    }
}

/// The panel is never key, so the first click must reach the row instead of activating the window.
private final class SuggestionHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }
}

/// The rounded list both suggestion panels show, scrolled to keep the highlighted row in view.
struct SuggestionListBox<ID: Hashable, Row: View>: View {
    let ids: [ID]
    let highlighted: Int?
    let label: String
    let row: (Int) -> Row

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                        row(index).id(id)
                    }
                }
                .padding(4)
            }
            .onChange(of: highlighted, initial: true) { _, index in
                guard let index, ids.indices.contains(index) else { return }
                proxy.scrollTo(ids[index])
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// One row of a suggestion list, highlighted like a selected menu item and read out as one element.
struct SuggestionRow<Label: View>: View {
    let isHighlighted: Bool
    let spoken: String
    let onPick: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: onPick) {
            label
                .foregroundStyle(isHighlighted ? .white : .primary)
                .padding(.horizontal, 6)
                .frame(height: SuggestionMetrics.rowHeight)
                .contentShape(Rectangle())
                .background(isHighlighted ? Color(nsColor: .selectedContentBackgroundColor) : .clear, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }
}
