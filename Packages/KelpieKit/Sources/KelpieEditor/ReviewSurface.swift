import AppKit
import KelpieCore

/// Where the screen stood, by file path and line numbers, so it survives files moving above it and a change of layout.
public struct DiffAnchor: Equatable, Sendable {
    let path: String
    let oldNumber: Int?
    let newNumber: Int?
    let later: [String]
}

/// A review on screen, unified or side by side.
@MainActor
public protocol ReviewSurface: NSView {
    var textView: NSTextView { get }
    var topFile: Int? { get }
    var anchor: DiffAnchor? { get }
    var onTopFileChange: ((Int?) -> Void)? { get set }
    var onShowFile: ((Int) -> Void)? { get set }
    func show(_ documents: DiffDocuments, files: [FileDiff])
    func scroll(toFile index: Int)
    func scroll(to anchor: DiffAnchor)
    func end()
    func apply(_ style: EditorStyle)
}
