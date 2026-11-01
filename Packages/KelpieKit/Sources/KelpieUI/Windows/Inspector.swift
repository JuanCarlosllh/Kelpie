import AppKit
import KelpieCore
import SwiftUI

struct Inspector: View {
    static let widths = 220.0 ... 400.0
    static let standardWidth = 280.0

    static func splitItem(in view: NSView) -> NSSplitViewItem? {
        let items = ((view as? NSSplitView)?.delegate as? NSSplitViewController)?.splitViewItems ?? []
        return items.first { $0.behavior == .inspector } ?? view.subviews.lazy.compactMap(splitItem(in:)).first
    }

    let model: WorkspaceModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                ForEach(InspectorSection.allCases, id: \.self) { section in
                    let isSelected = section == model.inspectorSection
                    Button {
                        model.run(.selectInspectorSection, ["section": section.rawValue])
                    } label: {
                        Image(systemName: section.symbol)
                            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
                    .buttonStyle(.borderless)
                    .help(section.title)
                    .accessibilityLabel(section.title)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity, minHeight: TerminalStack.stripHeight)
            Divider()
            ContentUnavailableView(model.inspectorSection.title, systemImage: model.inspectorSection.symbol)
                .frame(maxHeight: .infinity)
        }
        .overlay(alignment: .top) { Divider().allowsHitTesting(false) }
    }
}
