import AppKit

extension NSScrollView {
    /// Without wrapping the text grows to its longest line, and the view scrolls sideways.
    func wrap(_ textView: NSTextView, _ wraps: Bool) {
        guard textView.textContainer?.widthTracksTextView != wraps else { return }
        let unbounded = CGFloat(Float.greatestFiniteMagnitude)
        hasHorizontalScroller = !wraps
        textView.isHorizontallyResizable = !wraps
        textView.textContainer?.widthTracksTextView = wraps
        textView.textContainer?.containerSize = NSSize(width: wraps ? contentSize.width : unbounded, height: unbounded)
        if wraps { textView.setFrameSize(NSSize(width: contentSize.width, height: textView.frame.height)) }
        tile()
    }
}
