import AppKit

/// Draws the title like a native one, with a gap above the branch that AppKit offers no setting for.
final class WindowTitleView: NSStackView {
    static let branchGap = 2.0
    /// The native title starts this much further from the sidebar than a toolbar item does.
    private static let nativeIndent = 12.0

    let name = NSTextField(labelWithString: "")
    let branch = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = Self.branchGap
        edgeInsets.left = Self.nativeIndent
        name.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        branch.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        branch.textColor = .secondaryLabelColor
        for label in [name, branch] {
            label.lineBreakMode = .byTruncatingTail
            addArrangedSubview(label)
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    func show(_ title: WindowTitle) {
        name.stringValue = title.title
        branch.stringValue = title.subtitle
        branch.isHidden = title.subtitle.isEmpty
        // The toolbar centres the item, and the inset balances the gap so only the branch moves down.
        edgeInsets.top = branch.isHidden ? 0 : Self.branchGap
    }
}
