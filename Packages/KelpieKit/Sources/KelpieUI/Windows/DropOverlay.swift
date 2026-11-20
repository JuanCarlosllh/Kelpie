import AppKit

final class DropOverlay: NSView {
    private var target: CGRect?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.3).cgColor
        alphaValue = 0
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }

    /// An overlay that is still fading out glides to the new place instead of jumping.
    func show(_ rect: CGRect) {
        guard rect != target else { return }
        target = rect
        if alphaValue <= 0 { frame = rect }
        animate {
            frame = rect
            alphaValue = 1
        }
    }

    func hide() {
        guard target != nil else { return }
        target = nil
        animate { alphaValue = 0 }
    }

    private func animate(_ changes: () -> Void) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return changes() }
        NSAnimationContext.animate(.snappy(duration: 0.2), changes: changes)
    }
}
