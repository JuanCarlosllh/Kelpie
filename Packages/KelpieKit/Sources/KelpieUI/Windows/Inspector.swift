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
        Group {
            switch model.inspectorSection {
            case .files: FilesSection(model: model)
            case .pullRequest: PullRequestSection(model: model)
            case .sourceControl: ContentUnavailableView(model.inspectorSection.title, systemImage: model.inspectorSection.symbol)
            }
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .top) { Divider().allowsHitTesting(false) }
    }
}
