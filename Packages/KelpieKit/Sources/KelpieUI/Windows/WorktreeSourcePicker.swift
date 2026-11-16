import AppKit
import KelpieCore
import SwiftUI

/// An AppKit segmented control, because a SwiftUI segmented picker on macOS shows either the symbol or the title, not both.
struct WorktreeSourcePicker: NSViewRepresentable {
    let selection: WorktreeForm.Segment
    let onSelect: (WorktreeForm.Segment) -> Void

    func makeNSView(context: Context) -> NSSegmentedControl {
        let segments = WorktreeForm.Segment.allCases
        let control = NSSegmentedControl(
            labels: segments.map(\.title), trackingMode: .selectOne, target: context.coordinator, action: #selector(Coordinator.changed(_:)),
        )
        for (index, segment) in segments.enumerated() {
            control.setImage(NSImage(systemSymbolName: segment.symbol, accessibilityDescription: nil), forSegment: index)
            control.setToolTip("\(segment.title) ⌘\(index + 1)", forSegment: index)
        }
        control.setAccessibilityLabel("Source")
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.onSelect = onSelect
        control.selectedSegment = WorktreeForm.Segment.allCases.firstIndex(of: selection) ?? -1
        control.isEnabled = context.environment.isEnabled
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    @MainActor
    final class Coordinator: NSObject {
        var onSelect: (WorktreeForm.Segment) -> Void

        init(onSelect: @escaping (WorktreeForm.Segment) -> Void) {
            self.onSelect = onSelect
        }

        @objc func changed(_ control: NSSegmentedControl) {
            let segments = WorktreeForm.Segment.allCases
            guard segments.indices.contains(control.selectedSegment) else { return }
            onSelect(segments[control.selectedSegment])
        }
    }
}

extension WorktreeForm.Segment {
    var title: String {
        switch self {
        case .smart: "Smart"
        case .branch: "Branch"
        case .name: "Name"
        }
    }

    var symbol: String {
        switch self {
        case .smart: "sparkles"
        case .branch: "arrow.triangle.branch"
        case .name: "character.cursor.ibeam"
        }
    }
}
