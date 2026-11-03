import AppKit
import KelpieCore
import SwiftUI

/// The header over the reader: the file, why the text on screen is not current, the text width, and Edit.
final class MarkdownPage: NSView {
    private static let headerHeight = 30.0
    private let header = NSHostingView(rootView: AnyView(EmptyView()))
    private let body: NSView

    init(body: NSView) {
        self.body = body
        super.init(frame: .zero)
        header.safeAreaRegions = []
        addSubview(header)
        addSubview(body)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    func show(_ view: MarkdownHeader) {
        header.rootView = AnyView(view)
    }

    override func layout() {
        super.layout()
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight)
        body.frame = NSRect(x: 0, y: Self.headerHeight, width: bounds.width, height: max(0, bounds.height - Self.headerHeight))
    }
}

struct MarkdownHeader: View {
    let path: String
    let note: String?
    let canEdit: Bool
    let width: MarkdownWidth
    let choose: (MarkdownWidth) -> Void
    let edit: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: path)
                .lineLimit(1)
                .truncationMode(.head)
                .font(.callout.monospaced())
            if let note {
                Label {
                    Text(verbatim: note).lineLimit(1)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .labelStyle(.titleAndIcon)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Menu("Text Width", systemImage: "arrow.left.and.right") {
                Picker("Text Width", selection: Binding(get: { width }, set: choose)) {
                    ForEach(MarkdownWidth.allCases, id: \.self) { width in
                        Text(verbatim: width.title).tag(width)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Text Width")
            Button("Edit", systemImage: "square.and.pencil", action: edit)
                .help(CommandDescriptor.openFile.title)
                .disabled(!canEdit)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.callout)
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}
