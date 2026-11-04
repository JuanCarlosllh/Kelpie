import AppKit
import KelpieCore

/// The cells of the Source Control outline. Text goes in through `stringValue`, so paths and subjects are never read as markup.
@MainActor
enum ChangeCells {
    private static let detailFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    private static let sectionGap = 6.0

    static func view(for node: ChangeNode, in outline: NSOutlineView, owner: Any?) -> NSView {
        switch node.kind {
        case let .section(section):
            let cell = reuse(SectionChangeCell.self, in: outline, owner: owner)
            cell.show(section)
            return cell
        case let .file(file):
            let cell = reuse(FileChangeCell.self, in: outline, owner: owner)
            cell.show(file)
            return cell
        case let .commit(commit):
            let cell = reuse(CommitChangeCell.self, in: outline, owner: owner)
            cell.show(commit, detailFont: detailFont)
            return cell
        case let .more(text):
            let cell = reuse(MoreChangeCell.self, in: outline, owner: owner)
            cell.textField?.stringValue = text
            return cell
        }
    }

    /// A commit takes a second line for its detail, measured from the fonts, so it follows the sidebar icon size.
    static func height(of kind: ChangeNode.Kind, rowHeight: Double) -> Double {
        switch kind {
        case .commit: rowHeight + (detailFont.ascender - detailFont.descender + detailFont.leading).rounded(.up)
        case .section: rowHeight + sectionGap
        case .file, .more: rowHeight
        }
    }

    private static func reuse<Cell: NSTableCellView>(_: Cell.Type, in outline: NSOutlineView, owner: Any?) -> Cell {
        let identifier = NSUserInterfaceItemIdentifier(String(describing: Cell.self))
        if let reused = outline.makeView(withIdentifier: identifier, owner: owner) as? Cell { return reused }
        let created = Cell()
        created.identifier = identifier
        return created
    }

    static func label(lineBreak: NSLineBreakMode) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.lineBreakMode = lineBreak
        label.maximumNumberOfLines = 1
        label.cell?.truncatesLastVisibleLine = true
        return label
    }

    static func center(_ view: NSView, at start: Double, width: Double, in bounds: NSRect) {
        let height = view.fittingSize.height
        view.frame = NSRect(x: start, y: ((bounds.height - height) / 2).rounded(), width: max(0, width), height: height)
    }
}

/// Icon, name, folder, counts and status letter, as Xcode's project navigator shows a changed file.
final class FileChangeCell: NSTableCellView {
    private static let spacing = 6.0
    private static let iconSize = 16.0
    private static let nameStart = 22.0
    private static let trailingInset = 2.0

    let folder = ChangeCells.label(lineBreak: .byTruncatingHead)
    let counts = ChangeCells.label(lineBreak: .byClipping)
    let letter = ChangeCells.label(lineBreak: .byClipping)

    override init(frame: NSRect) {
        super.init(frame: frame)
        let icon = NSImageView()
        let name = ChangeCells.label(lineBreak: .byTruncatingMiddle)
        folder.textColor = .secondaryLabelColor
        for view in [icon, name, folder, counts, letter] as [NSView] {
            addSubview(view)
        }
        imageView = icon
        textField = name
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func show(_ file: SourceControlContent.File) {
        textField?.stringValue = file.name
        folder.stringValue = file.folder
        imageView?.image = FileIcon.image(named: file.name, isFolder: false)
        letter.stringValue = file.letter
        letter.textColor = Self.tint(file.change.status)
        counts.attributedStringValue = Self.text(file.counts)
        toolTip = file.change.previousPath.map { "\($0) to \(file.change.path)" } ?? file.change.path
        setAccessibilityLabel(file.accessibilityLabel)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let name = textField, let icon = imageView else { return }
        let size = name.font?.pointSize ?? NSFont.systemFontSize
        folder.font = .systemFont(ofSize: size)
        counts.font = .monospacedDigitSystemFont(ofSize: size - 1, weight: .regular)
        letter.font = .monospacedSystemFont(ofSize: size - 1, weight: .semibold)
        icon.frame = NSRect(x: 2, y: ((bounds.height - Self.iconSize) / 2).rounded(), width: Self.iconSize, height: Self.iconSize)

        let letterWidth = letter.fittingSize.width
        var trailing = bounds.width - Self.trailingInset - letterWidth
        ChangeCells.center(letter, at: trailing, width: letterWidth, in: bounds)
        trailing -= Self.spacing
        let fit = ChangeRowFit(
            width: trailing - Self.nameStart,
            name: name.fittingSize.width,
            folder: folder.stringValue.isEmpty ? 0 : folder.fittingSize.width,
            counts: counts.stringValue.isEmpty ? 0 : counts.fittingSize.width,
            spacing: Self.spacing,
        )
        counts.isHidden = !fit.showsCounts
        folder.isHidden = !fit.showsFolder
        if fit.showsCounts {
            let width = counts.fittingSize.width
            trailing -= width
            ChangeCells.center(counts, at: trailing, width: width, in: bounds)
            trailing -= Self.spacing
        }
        let nameWidth = min(name.fittingSize.width, trailing - Self.nameStart)
        ChangeCells.center(name, at: Self.nameStart, width: nameWidth, in: bounds)
        let folderStart = Self.nameStart + nameWidth + Self.spacing
        ChangeCells.center(folder, at: folderStart, width: trailing - folderStart, in: bounds)
    }

    private static func text(_ counts: SourceControlContent.Counts) -> NSAttributedString {
        guard !counts.isBinary else { return NSAttributedString(string: counts.text, attributes: [.foregroundColor: NSColor.secondaryLabelColor]) }
        let text = NSMutableAttributedString()
        if let added = counts.added { text.append(NSAttributedString(string: added, attributes: [.foregroundColor: NSColor.systemGreen])) }
        if counts.added != nil, counts.removed != nil { text.append(NSAttributedString(string: " ")) }
        if let removed = counts.removed { text.append(NSAttributedString(string: removed, attributes: [.foregroundColor: NSColor.systemRed])) }
        return text
    }

    private static func tint(_ status: ChangeStatus) -> NSColor {
        switch status {
        case .added, .untracked: .systemGreen
        case .deleted: .systemRed
        case .renamed: .systemPurple
        case .conflicted: .systemOrange
        case .modified: .systemBlue
        }
    }
}

/// The subject over the short hash, age and counts, as a history list shows a commit.
final class CommitChangeCell: NSTableCellView {
    private static let inset = 2.0

    let detail = ChangeCells.label(lineBreak: .byTruncatingTail)

    override init(frame: NSRect) {
        super.init(frame: frame)
        let subject = ChangeCells.label(lineBreak: .byTruncatingTail)
        detail.textColor = .secondaryLabelColor
        addSubview(subject)
        addSubview(detail)
        textField = subject
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func show(_ commit: SourceControlContent.Commit, detailFont: NSFont) {
        textField?.stringValue = commit.subject
        textField?.textColor = commit.isMerge ? .secondaryLabelColor : .labelColor
        detail.font = detailFont
        detail.stringValue = commit.detail
        toolTip = commit.subject
        setAccessibilityLabel("\(commit.subject), \(commit.detail)")
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let subject = textField else { return }
        let width = bounds.width - 2 * Self.inset
        let subjectHeight = subject.fittingSize.height
        let detailHeight = detail.fittingSize.height
        let top = ((bounds.height + subjectHeight + detailHeight) / 2).rounded()
        subject.frame = NSRect(x: Self.inset, y: top - subjectHeight, width: width, height: subjectHeight)
        detail.frame = NSRect(x: Self.inset, y: top - subjectHeight - detailHeight, width: width, height: detailHeight)
    }
}

final class SectionChangeCell: NSTableCellView {
    private let count = ChangeCells.label(lineBreak: .byClipping)

    override init(frame: NSRect) {
        super.init(frame: frame)
        let title = ChangeCells.label(lineBreak: .byTruncatingTail)
        title.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        title.textColor = .secondaryLabelColor
        count.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        count.textColor = .tertiaryLabelColor
        addSubview(title)
        addSubview(count)
        textField = title
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func show(_ section: SourceControlContent.Section) {
        textField?.stringValue = section.title
        count.stringValue = String(section.count)
        setAccessibilityLabel("\(section.title), \(section.count)")
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let title = textField else { return }
        let countWidth = count.fittingSize.width
        let titleWidth = min(title.fittingSize.width, bounds.width - countWidth - 10)
        ChangeCells.center(title, at: 2, width: titleWidth, in: bounds)
        ChangeCells.center(count, at: 2 + titleWidth + 6, width: countWidth, in: bounds)
    }
}

final class MoreChangeCell: NSTableCellView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        let text = ChangeCells.label(lineBreak: .byTruncatingTail)
        text.textColor = .secondaryLabelColor
        addSubview(text)
        textField = text
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func layout() {
        super.layout()
        guard let text = textField else { return }
        ChangeCells.center(text, at: 2, width: bounds.width - 4, in: bounds)
    }
}
