import CoreGraphics

/// The window frame that fits the inspector, kept on the screen.
struct InspectorRoom: Equatable {
    let frame: CGRect
    let hidesSidebar: Bool

    init(frame: CGRect, hidesSidebar: Bool) {
        self.frame = frame
        self.hidesSidebar = hidesSidebar
    }

    init(window: CGRect, screen: CGRect, sidebar: Double?, inspector: Double) {
        let hidesSidebar = sidebar != nil && Self.width(sidebar: sidebar, inspector: inspector) > screen.width
        let needed = Self.width(sidebar: hidesSidebar ? nil : sidebar, inspector: inspector)
        var frame = window
        if frame.width < needed {
            frame.size.width = min(needed, screen.width)
            frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
        }
        self.init(frame: frame, hidesSidebar: hidesSidebar)
    }

    /// SwiftUI keeps the terminals at least as wide as the inspector, so the inspector counts twice.
    static func width(sidebar: Double?, inspector: Double) -> Double {
        (sidebar ?? 0) + 2 * inspector
    }
}
