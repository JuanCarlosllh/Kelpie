import AppKit
import KelpieCore

/// Shows the chosen colour in the Dock and the app switcher. Finder, and the Dock after quit, keep the bundle icon.
@MainActor
public final class DockIcon: AppIconConfiguring {
    public init() {}

    public func apply(_ style: AppIconStyle) {
        NSApplication.shared.applicationIconImage = Self.image(for: style)
    }

    /// The rendered art fills its square, and Dock icons keep 100 of 1024 points free on each side.
    static func image(for style: AppIconStyle) -> NSImage? {
        guard style != .automatic,
              let url = Bundle.module.url(forResource: style.rawValue, withExtension: "png", subdirectory: "app-icons"),
              let art = NSImage(contentsOf: url)
        else { return nil }
        return NSImage(size: NSSize(width: 256, height: 256), flipped: false) { bounds in
            let margin = bounds.width * 100 / 1024
            art.draw(in: bounds.insetBy(dx: margin, dy: margin))
            return true
        }
    }
}
