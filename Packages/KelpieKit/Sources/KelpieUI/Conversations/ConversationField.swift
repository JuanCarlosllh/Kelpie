import AppKit
import SwiftUI

/// The conversation's text field. A SwiftUI field cannot hold a chip, so this is a text view that grows to `maxLines` and then scrolls.
struct ConversationField: NSViewRepresentable {
    let text: String
    let placeholder: String
    let isEnabled: Bool
    let accessibilityLabel: String
    /// A draft that starts with `!` runs in the agent's shell, so its text turns orange.
    var isShell = false
    var maxLines = 8
    /// Each new value takes the keyboard focus once, without fighting the user over it as a two-way binding would.
    var focusRequest = 0
    @Binding var height: CGFloat
    @Binding var isFocused: Bool
    let onChange: (String) -> Void
    let onImages: ([DraftImage]) -> Void
    let onReturn: () -> Void
    let onEscape: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = ConversationTextView(usingTextLayoutManager: false)
        textView.delegate = context.coordinator
        textView.field = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.typingAttributes = DraftText.attributes
        textView.registerForDraggedTypes(DraftImage.pasteboardTypes)
        textView.setAccessibilityLabel(accessibilityLabel)
        textView.textStorage?.setAttributedString(DraftText.attributed(text))
        context.coordinator.shown = text

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = textView
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.field = self
        guard let textView = scroll.documentView as? ConversationTextView else { return }
        textView.placeholder = placeholder
        textView.isEditable = isEnabled
        textView.isSelectable = isEnabled
        if focusRequest != context.coordinator.focusRequest {
            context.coordinator.focusRequest = focusRequest
            textView.window?.makeFirstResponder(textView)
        }
        if text != context.coordinator.shown {
            context.coordinator.shown = text
            textView.textStorage?.setAttributedString(DraftText.attributed(text))
            textView.setSelectedRange(NSRange(location: textView.textStorage?.length ?? 0, length: 0))
            context.coordinator.colouredShell = nil
        }
        if context.coordinator.colouredShell != isShell, let storage = textView.textStorage {
            context.coordinator.colouredShell = isShell
            let colour = isShell ? NSColor.systemOrange : NSColor.labelColor
            storage.addAttribute(.foregroundColor, value: colour, range: NSRange(location: 0, length: storage.length))
            textView.typingAttributes = DraftText.attributes(shell: isShell)
        }
        textView.needsDisplay = true
        context.coordinator.measure(textView)
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var field: ConversationField
        /// The draft as the text view last showed it, so the model's echo of a keystroke rebuilds nothing.
        var shown = ""
        var colouredShell: Bool?
        var focusRequest = 0

        init(_ field: ConversationField) {
            self.field = field
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? ConversationTextView, let storage = textView.textStorage else { return }
            shown = DraftText.plain(storage)
            field.onChange(shown)
            measure(textView)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            (notification.object as? NSTextView)?.typingAttributes = DraftText.attributes(shell: field.isShell)
        }

        func textView(_: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)) where NSApp.currentEvent?.modifierFlags.contains(.shift) == true:
                return false
            case #selector(NSResponder.insertNewline(_:)):
                field.onReturn()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                field.onEscape()
                return true
            default:
                return false
            }
        }

        func measure(_ textView: NSTextView) {
            guard let layout = textView.layoutManager, let container = textView.textContainer else { return }
            layout.ensureLayout(for: container)
            let line = layout.defaultLineHeight(for: DraftText.font)
            let used = layout.usedRect(for: container).height
            let height = min(max(used, line), line * CGFloat(field.maxLines)).rounded(.up)
            guard abs(height - field.height) > 0.5 else { return }
            DispatchQueue.main.async { self.field.height = height }
        }

        func focusChanged(_ focused: Bool) {
            guard field.isFocused != focused else { return }
            DispatchQueue.main.async { self.field.isFocused = focused }
        }

        func attach(_ images: [DraftImage]) {
            field.onImages(images)
        }
    }
}

/// Pasted links turn into chips and pasted images into attachments. A copy gives the links back as text.
final class ConversationTextView: NSTextView {
    weak var field: ConversationField.Coordinator?
    var placeholder = "" {
        didSet { if placeholder != oldValue { needsDisplay = true } }
    }

    private var lastWidth: CGFloat = 0

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(self) }
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { field?.focusChanged(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { field?.focusChanged(false) }
        return resigned
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        guard abs(size.width - lastWidth) > 0.5 else { return }
        lastWidth = size.width
        field?.measure(self)
    }

    /// AppKit enables Paste only for these types, and without images a screenshot on the clipboard pastes nothing.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        super.readablePasteboardTypes + DraftImage.pasteboardTypes
    }

    override func paste(_: Any?) {
        absorb(NSPasteboard.general)
    }

    override func pasteAsPlainText(_: Any?) {
        absorb(NSPasteboard.general)
    }

    override func pasteAsRichText(_: Any?) {
        absorb(NSPasteboard.general)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let images = DraftImage.read(from: sender.draggingPasteboard)
        guard !images.isEmpty else { return super.performDragOperation(sender) }
        field?.attach(images)
        return true
    }

    override func copy(_: Any?) {
        guard let storage = textStorage, selectedRange().length > 0 else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(DraftText.plain(storage.attributedSubstring(from: selectedRange())), forType: .string)
    }

    override func cut(_ sender: Any?) {
        copy(sender)
        insertText("", replacementRange: selectedRange())
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        NSAttributedString(string: placeholder, attributes: [.font: DraftText.font, .foregroundColor: NSColor.placeholderTextColor])
            .draw(at: textContainerOrigin)
    }

    private func absorb(_ pasteboard: NSPasteboard) {
        guard isEditable else { return }
        let images = DraftImage.read(from: pasteboard)
        if !images.isEmpty {
            field?.attach(images)
        } else if let text = pasteboard.string(forType: .string) {
            insertText(DraftText.attributed(text), replacementRange: selectedRange())
        }
    }
}
