import AppKit
import KelpieCore
import SwiftUI

/// The orchestrator's workers, or the preview of one of them, which slides in over the list from the trailing edge.
/// Both pages stay built, so the list keeps its scroll position while a preview shows.
struct WorkerColumnView: View {
    let model: WorkspaceModel
    let showsPreview: Bool
    let animation: Animation?
    @State private var lastPreview: ShownPreview?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                WorkerDashboardView(model: model)
                    .offset(x: showsPreview ? -proxy.size.width : 0)
                    .disabled(showsPreview)
                    .accessibilityHidden(showsPreview)
                WorkerPreviewView(model: model, preview: model.preview ?? lastPreview)
                    .offset(x: showsPreview ? 0 : proxy.size.width)
                    .disabled(!showsPreview)
                    .accessibilityHidden(!showsPreview)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .clipped()
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(animation, value: showsPreview)
        .onChange(of: model.preview, initial: true) { _, preview in
            if let preview { lastPreview = preview }
        }
    }
}

extension WorkerPlacement {
    var outerEdge: CGRectEdge {
        self == .right ? .maxXEdge : .minXEdge
    }

    var innerEdge: CGRectEdge {
        self == .right ? .minXEdge : .maxXEdge
    }

    /// The column grows away from the side it sits on.
    func directions(width: Double, widest: Double) -> NSHorizontalDirection.Set {
        let grows: NSHorizontalDirection.Set = self == .right ? .left : .right
        var directions: NSHorizontalDirection.Set = []
        if width < widest { directions.formUnion(grows) }
        if width > WorkerColumn.widths.lowerBound { directions.formUnion(grows == .left ? .right : .left) }
        return directions
    }
}

enum WorkerColumn {
    static let widths = 260.0 ... 520.0
    static let standardWidth = 320.0
    static let terminalMinWidth = 240.0

    static func width(_ saved: Double?) -> Double {
        min(max(saved ?? standardWidth, widths.lowerBound), widths.upperBound)
    }
}
