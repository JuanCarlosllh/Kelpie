/// Receives the column width of every reader whenever its setting changes.
@MainActor
public protocol MarkdownConfiguring: AnyObject {
    func apply(_ width: MarkdownWidth)
}
