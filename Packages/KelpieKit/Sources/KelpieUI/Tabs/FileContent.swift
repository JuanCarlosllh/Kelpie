import AppKit
import KelpieCore
import KelpieEditor

struct FileKind: DocumentKind {
    let kind = TabKind.file

    func exists(_ location: String) -> Bool {
        File.exists(location)
    }

    func open(_ location: String, lookChanged: @escaping () -> Void) throws -> any TabContent {
        try FileContent(file: TextFile.read(location), lookChanged: lookChanged)
    }
}

@MainActor
final class FileContent: TabContent {
    private let editor: EditorView

    init(file: TextFile, lookChanged: @escaping () -> Void) {
        editor = EditorView(file: file)
        editor.onChange = lookChanged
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

    func text() throws(TerminalError) -> String {
        editor.text
    }

    func save() throws(TextFileError) {
        try editor.save()
    }

    func end() {}
}
