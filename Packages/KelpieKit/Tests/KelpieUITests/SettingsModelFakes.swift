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

    private(set) var caps: [WorkerCap] = []

    func apply(_ placement: WorkerPlacement) {
        placements.append(placement)
    }

    func apply(_ cap: WorkerCap) {
        caps.append(cap)
    }
}

@MainActor
final class ShownIcons: AppIconConfiguring {
    private(set) var styles: [AppIconStyle] = []

    func apply(_ style: AppIconStyle) {
        styles.append(style)
    }
}
