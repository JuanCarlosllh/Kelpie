import AppKit
import SwiftUI

/// The time of a message or a reply and a Copy button, at its row's top trailing corner while the pointer is over the row.
final class HoverBar: FlippedView {
    private static let height: CGFloat = 22
    private static let padding: CGFloat = 6

    let time: String?
    private let copy: () -> Void
    private let button: NSButton

    init(time: String?, copy: @escaping () -> Void) {
        self.time = time
        self.copy = copy
        button = NSButton(image: Self.symbol("doc.on.doc"), target: nil, action: nil)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        var leading = Self.padding
        if let time {
            let label = NSTextField(labelWithString: time)
            label.font = NSFont.preferredFont(forTextStyle: .caption1)
            label.textColor = .tertiaryLabelColor
            label.sizeToFit()
            label.setFrameOrigin(NSPoint(x: leading, y: ((Self.height - label.frame.height) / 2).rounded()))
            addSubview(label)
            leading = label.frame.maxX + 2
        }
        button.target = self
        button.action = #selector(copyNow)
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = "Copy"
        button.setAccessibilityLabel("Copy")
        button.frame = NSRect(x: leading, y: 2, width: 22, height: Self.height - 4)
        addSubview(button)
        frame.size = NSSize(width: button.frame.maxX + Self.padding - 2, height: Self.height)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        layer?.borderColor = ReplyStyle.boxBorder.cgColor
    }

    private static func symbol(_ name: String) -> NSImage {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
        return image.withSymbolConfiguration(.init(pointSize: 11, weight: .regular)) ?? image
    }

    @objc private func copyNow() {
        copy()
        button.image = Self.symbol("checkmark")
        button.setAccessibilityLabel("Copied")
    }
}

/// The time and a Copy button at the top trailing corner while the pointer is over the row, as `HoverBar` shows them on the rows AppKit draws.
struct HoverActions: ViewModifier {
    let text: String
    let date: Date?
    @State private var isHovering = false
    @State private var isCopied = false

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                isHovering = hovering
                if !hovering { isCopied = false }
            }
            .overlay(alignment: .topTrailing) {
                if isHovering {
                    HStack(spacing: 2) {
                        if let date { Text(date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.tertiary) }
                        Button("Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc") {
                            Self.copy(text)
                            isCopied = true
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Copy")
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(nsColor: ReplyStyle.boxBorder)))
                }
            }
            .accessibilityAction(named: "Copy") { Self.copy(text) }
    }
}
