import KelpieCore
@testable import KelpieUI

@MainActor
final class ShownReaders: MarkdownConfiguring {
    private(set) var widths: [MarkdownWidth] = []

    func apply(_ width: MarkdownWidth) {
        widths.append(width)
    }
}

@MainActor
final class ShownWorkers: WorkerPlacementConfiguring {
    private(set) var placements: [WorkerPlacement] = []

    func apply(_ placement: WorkerPlacement) {
        placements.append(placement)
    }
}

@MainActor
final class ShownIcons: AppIconConfiguring {
    private(set) var styles: [AppIconStyle] = []

    func apply(_ style: AppIconStyle) {
        styles.append(style)
    }
}
