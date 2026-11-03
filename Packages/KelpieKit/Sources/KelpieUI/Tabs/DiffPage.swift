import AppKit
import KelpieCore
import SwiftUI

/// The header over the review, the bar naming the file at the top, and the review, a message, or a spinner while git reads.
final class DiffPage: NSView {
    private static let headerHeight = 30.0
    private static let barHeight = 24.0
    private let header = NSHostingView(rootView: AnyView(EmptyView()))
    private let bar = NSHostingView(rootView: AnyView(EmptyView()))
    private var body: NSView?
    private var shownMessage: String??

    init() {
        super.init(frame: .zero)
        header.safeAreaRegions = []
        bar.safeAreaRegions = []
        addSubview(header)
        addSubview(bar)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    func show(header view: DiffHeader, bar file: FileBar?, body diff: NSView?, message: String?) {
        header.rootView = AnyView(view)
        bar.rootView = AnyView(file)
        bar.isHidden = file == nil
        if let diff {
            if diff !== body { swap(to: diff) }
            shownMessage = nil
        } else if body == nil || shownMessage != .some(message) {
            swap(to: Self.placeholder(message))
            shownMessage = .some(message)
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight)
        let top = Self.headerHeight + (bar.isHidden ? 0 : Self.barHeight)
        bar.frame = NSRect(x: 0, y: Self.headerHeight, width: bounds.width, height: Self.barHeight)
        body?.frame = NSRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
    }

    private func swap(to next: NSView) {
        body?.removeFromSuperview()
        body = next
        addSubview(next)
    }

    private static func placeholder(_ message: String?) -> NSView {
        let view = NSHostingView(rootView: Group {
            if let message {
                ContentUnavailableView(message, systemImage: "plusminus")
            } else {
                ProgressView()
            }
        })
        view.safeAreaRegions = []
        return view
    }
}

struct DiffHeader: View {
    let scope: String
    let summary: String?
    let problem: String?
    let canStep: Bool
    let isSplit: Bool
    let act: (DiffAction) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: scope).fontWeight(.semibold).lineLimit(1)
            if let summary {
                Text(verbatim: summary).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            }
            if let problem {
                Label {
                    Text(verbatim: problem).lineLimit(1)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(CommandDescriptor.previousDiff.title, systemImage: "chevron.up") { act(.previous) }
                .help(CommandDescriptor.previousDiff.title)
                .disabled(!canStep)
            Button(CommandDescriptor.nextDiff.title, systemImage: "chevron.down") { act(.next) }
                .help(CommandDescriptor.nextDiff.title)
                .disabled(!canStep)
            Toggle(isOn: Binding(get: { isSplit }, set: { act(.layout($0 ? .split : .unified)) })) {
                Label("Side by Side", systemImage: "rectangle.split.2x1")
            }
            .toggleStyle(.button)
            .help("Side by Side")
            Button(CommandDescriptor.keepDiff.title, systemImage: "pin") { act(.keep) }
                .help(CommandDescriptor.keepDiff.title)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.callout)
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}

struct FileBar: View {
    let path: String
    let canOpen: Bool
    let open: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: path)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer(minLength: 8)
            Button(CommandDescriptor.openFile.title, systemImage: "doc.text", action: open)
                .help(CommandDescriptor.openFile.title)
                .disabled(!canOpen)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.callout.monospaced())
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(.bar)
    }
}
