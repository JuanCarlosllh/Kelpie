import AppKit
import KelpieCore
import KelpieEditor

/// What a tab shows. Terminals are one kind; files, and later markdown, images or a browser, are others.
@MainActor
public protocol TabContent: AnyObject {
    var view: NSView { get }
    var focusTarget: NSView { get }
    var look: TabLook { get }
    func text() throws(TerminalError) -> String
    func end()
    /// Tells the content its tab, for buttons inside it that run a command on that tab while the keys stay elsewhere.
    func attach(as id: TabID, run: @escaping (CommandDescriptor, [String: String]) -> Void)
    /// The editor settings of the window, for tabs that show text.
    func apply(_ style: EditorStyle)
}

public extension TabContent {
    func attach(as _: TabID, run _: @escaping (CommandDescriptor, [String: String]) -> Void) {}

    func apply(_: EditorStyle) {}
}

public struct TabLook: Equatable, Sendable {
    public var title: String
    public var symbol: String?
    public var exitCode: UInt32?
    public var isEdited: Bool

    public init(title: String, symbol: String? = nil, exitCode: UInt32? = nil, isEdited: Bool = false) {
        self.title = title
        self.symbol = symbol
        self.exitCode = exitCode
        self.isEdited = isEdited
    }
}

/// A kind of tab that is not a terminal. Registering one in `AppDelegate` lets restore bring its tabs back.
@MainActor
public protocol DocumentKind {
    var kind: TabKind { get }
    func exists(_ location: String) -> Bool
    /// The content calls `lookChanged` when its title or edited mark changes, so the window redraws the tab.
    func open(_ location: String, lookChanged: @escaping () -> Void) throws -> any TabContent
}
