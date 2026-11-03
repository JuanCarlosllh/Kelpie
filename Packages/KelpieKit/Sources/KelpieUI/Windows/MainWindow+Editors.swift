import KelpieCore
import KelpieEditor

extension MainWindow: EditorConfiguring {
    /// Every open file tab and review follows, in every space, and new tabs take the style as they open.
    public func apply(_ settings: EditorSettings) {
        guard settings != model.editorStyle.settings else { return }
        model.editorStyle = EditorStyle(settings: settings)
        for file in tabs.all(FileContent.self) {
            file.apply(model.editorStyle)
        }
        for review in tabs.all(DiffContent.self) {
            review.apply(model.editorStyle)
        }
    }
}
