import AppKit

@MainActor
enum ChangeCells {
    private static let text = NSUserInterfaceItemIdentifier("changeText")

    static func view(for node: ChangeNode, in outline: NSOutlineView, owner: Any?) -> NSView {
        let cell = outline.makeView(withIdentifier: text, owner: owner) as? NSTableCellView ?? makeText()
        cell.textField?.stringValue = switch node.kind {
        case let .section(section): section.title
        case let .file(file): file.name
        case let .commit(commit): commit.subject
        case let .more(more): more
        }
        return cell
    }

    private static func makeText() -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = text
        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            label.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -2),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        cell.textField = label
        return cell
    }
}
