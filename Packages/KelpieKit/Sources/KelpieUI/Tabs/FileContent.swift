import AppKit
import KelpieCore
import KelpieEditor

struct FileKind: DocumentKind {
    let kind = TabKind.file
    /// Without it the gutter shows no change marks.
    var changes: (any ChangeReading)?

    func exists(_ location: String) -> Bool {
        File.exists(location)
    }

    func open(_ location: String, lookChanged: @escaping () -> Void) throws -> any TabContent {
        try FileContent(file: TextFile.read(location), changes: changes, lookChanged: lookChanged)
    }
}

@MainActor
final class FileContent: TabContent {
    private static let typingPause: Duration = .milliseconds(300)

    private let editor: EditorView
    private let changes: (any ChangeReading)?
    /// Nil until git has answered, or outside a repository. Inside, nil means the branch added the file.
    private var base: String??
    private var marking: Task<Void, Never>?

    init(file: TextFile, changes: (any ChangeReading)?, lookChanged: @escaping () -> Void) {
        editor = EditorView(file: file)
        self.changes = changes
        editor.onChange = lookChanged
        editor.onTextChange = { [weak self] in self?.scheduleMarks() }
        refreshBase()
    }

    var view: NSView {
        editor
    }

    var focusTarget: NSView {
        editor.textView
    }

    var look: TabLook {
        TabLook(title: (editor.path as NSString).lastPathComponent, isEdited: editor.isEdited)
    }

    var changeMarks: [LineMark] {
        editor.changeMarks
    }

    func text() throws(TerminalError) -> String {
        editor.text
    }

    func save() throws(TextFileError) {
        try editor.save()
    }

    func end() {
        marking?.cancel()
    }

    func apply(_ style: EditorStyle) {
        editor.apply(style)
    }

    /// The branch may have moved, so the base is read again after each read of the space.
    func refreshBase() {
        guard let changes else { return }
        let path = editor.path
        marking?.cancel()
        marking = Task { [weak self] in
            let base: String??
            do throws(ChangeError) {
                base = try await .some(changes.base(ofFile: path))
            } catch {
                base = nil
            }
            guard let self, !Task.isCancelled else { return }
            self.base = base
            await mark()
        }
    }

    /// Tests wait here until the marks of the current text are in the gutter.
    func marksSettled() async {
        while let task = marking {
            await task.value
            if task == marking { return }
        }
    }

    private func scheduleMarks() {
        guard base != nil else { return }
        marking?.cancel()
        marking = Task { [weak self] in
            guard await (try? Task.sleep(for: Self.typingPause)) != nil else { return }
            await self?.mark()
        }
    }

    private func mark() async {
        guard let changes, let known = base else { return }
        let text = editor.text
        guard let original = known else {
            editor.changeMarks = Self.allAdded(text)
            return
        }
        guard let marks = try? await changes.marks(between: original, and: text), editor.text == text else { return }
        editor.changeMarks = marks
    }

    private static func allAdded(_ text: String) -> [LineMark] {
        let breaks = text.utf16.count { $0 == 0x0A }
        let count = text.isEmpty || text.hasSuffix("\n") ? breaks : breaks + 1
        return count == 0 ? [] : [LineMark(kind: .added, line: 1, count: count, oldLines: [])]
    }
}
