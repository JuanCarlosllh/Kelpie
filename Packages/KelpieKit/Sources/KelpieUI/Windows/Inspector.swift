import KelpieCore
import SwiftUI

struct Inspector: View {
    static let widths = 220.0 ... 400.0
    static let standardWidth = 280.0
    /// The 720 pt window minimum fits both panels at their minimum widths beside this floor.
    static let terminalFloor = 300.0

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
        }
        .overlay(alignment: .top) { Divider().allowsHitTesting(false) }
    }
}
