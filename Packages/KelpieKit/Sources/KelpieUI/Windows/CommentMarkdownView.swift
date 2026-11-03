import Foundation
import KelpieEditor
import SwiftUI

/// A comment's body. Equatable, so the markdown parses again only when the body changes.
struct CommentBody: View, Equatable {
    let markdown: String
    let emoji: [String: String]
    let base: URL?

    var body: some View {
        MarkdownBlocksView(blocks: CommentMarkdown.blocks(of: markdown, emoji: emoji, base: base))
            .textSelection(.enabled)
    }
}

struct MarkdownBlocksView: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks.indices, id: \.self) { index in
                MarkdownBlockView(block: blocks[index])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case let .paragraph(text):
            Text(text).fixedSize(horizontal: false, vertical: true)
        case let .heading(level, text):
            Text(text).font(Self.font(ofHeading: level)).padding(.top, 4).accessibilityAddTraits(.isHeader)
        case let .list(ordered, start, items):
            MarkdownListView(ordered: ordered, start: start, items: items)
        case let .quote(inner):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5).fill(.quaternary).frame(width: 3)
                MarkdownBlocksView(blocks: inner).foregroundStyle(.secondary)
            }
        case let .code(_, text):
            ScrollView(.horizontal) {
                Text(verbatim: text).font(.system(.caption, design: .monospaced)).padding(8)
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        case let .table(alignments, header, rows):
            MarkdownTableView(alignments: alignments, header: header, rows: rows)
        case .rule:
            Divider()
        case let .details(summary, isOpen, inner):
            MarkdownDetailsView(summary: summary, blocks: inner, isOpen: isOpen)
        }
    }

    /// The inspector is narrow, so headings stay at most a step above the callout body.
    private static func font(ofHeading level: Int) -> Font {
        switch level {
        case 1: .headline
        default: .callout.bold()
        }
    }
}

private struct MarkdownListView: View {
    let ordered: Bool
    let start: Int
    let items: [MarkdownItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    marker(of: items[index], at: index).frame(minWidth: 14, alignment: .trailing)
                    MarkdownBlocksView(blocks: items[index].blocks)
                }
            }
        }
    }

    @ViewBuilder
    private func marker(of item: MarkdownItem, at index: Int) -> some View {
        if let ticked = item.task {
            Image(systemName: ticked ? "checkmark.square.fill" : "square")
                .foregroundStyle(ticked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .accessibilityLabel(ticked ? "Done" : "To do")
        } else {
            Text(verbatim: ordered ? "\(start + index)." : "•").foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

/// Wide tables scroll sideways inside the card, and a long cell wraps instead of widening its column without end.
private struct MarkdownTableView: View {
    private static let cellWidth = 260.0

    let alignments: [PresentationIntent.TableColumn.Alignment]
    let header: [AttributedString]
    let rows: [[AttributedString]]

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(header.indices, id: \.self) { column in
                        cell(header[column], column: column).fontWeight(.semibold)
                    }
                }
                ForEach(rows.indices, id: \.self) { row in
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        ForEach(rows[row].indices, id: \.self) { column in
                            cell(rows[row][column], column: column)
                        }
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
            .padding(1)
        }
    }

    private func cell(_ text: AttributedString, column: Int) -> some View {
        CappedWidth(cap: Self.cellWidth) {
            Text(text).multilineTextAlignment(textAlignment(of: column))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .gridColumnAlignment(alignment(of: column))
    }

    private func alignment(of column: Int) -> HorizontalAlignment {
        switch alignments.indices.contains(column) ? alignments[column] : .left {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }

    private func textAlignment(of column: Int) -> TextAlignment {
        switch alignments.indices.contains(column) ? alignments[column] : .left {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }
}

/// A horizontal scroll view proposes no width, so text would never wrap. This proposes at most `cap`.
private struct CappedWidth: Layout {
    let cap: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = min(proposal.width ?? cap, cap)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

private struct MarkdownDetailsView: View {
    let summary: String
    let blocks: [MarkdownBlock]
    @State private var isOpen: Bool

    init(summary: String, blocks: [MarkdownBlock], isOpen: Bool) {
        self.summary = summary
        self.blocks = blocks
        _isOpen = State(initialValue: isOpen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { isOpen.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                    Text(verbatim: summary).fontWeight(.medium).multilineTextAlignment(.leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .hoverHighlight()
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen {
                MarkdownBlocksView(blocks: blocks).padding(.leading, 14)
            }
        }
    }
}
