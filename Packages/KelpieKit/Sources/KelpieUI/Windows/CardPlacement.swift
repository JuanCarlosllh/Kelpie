import CoreGraphics

/// Where the pull request card goes beside its glyph, in AppKit screen coordinates with y going up.
enum CardPlacement {
    static let gap = 8.0
    static let lift = 12.0

    static func frame(of size: CGSize, beside anchor: CGRect, within screen: CGRect) -> CGRect {
        let right = anchor.maxX + gap
        let left = right + size.width <= screen.maxX ? right : anchor.minX - gap - size.width
        let bottom = max(min(anchor.maxY + lift, screen.maxY) - size.height, screen.minY)
        return CGRect(origin: CGPoint(x: max(left, screen.minX), y: bottom), size: size)
    }
}
