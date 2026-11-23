import AppKit
import KelpieCore

extension DiffView {
    /// Unchanged files keep their colours. Those on screen paint at once and the rest one per pause, since painting every
    /// file of a large review in one go stalled the app on each live refresh. Changed files colour one by one after them.
    func colour() {
        colouring?.cancel()
        let document = document
        let files = files
        let onScreen = filesOnScreen
        var kept: [String: (file: FileDiff, highlights: [Highlight])] = [:]
        var later: [Int] = []
        var queue: [Int] = []
        for (index, file) in files.enumerated() {
            guard case .hunks = file.body else { continue }
            guard let cached = colours[file.change.path], cached.file == file else {
                queue.append(index)
                continue
            }
            kept[file.change.path] = cached
            guard onScreen?.contains(index) == false else {
                paint(cached.highlights, from: start(of: index, in: document))
                continue
            }
            later.append(index)
        }
        colours = kept
        let cached = kept
        let top = topFile ?? 0
        let fromTheTop = { (one: Int, other: Int) in (one < top ? 1 : 0, one) < (other < top ? 1 : 0, other) }
        later.sort(by: fromTheTop)
        queue.sort(by: fromTheTop)
        colouring = Task { [weak self] in
            for index in later {
                try? await Task.sleep(for: Self.repaintPause)
                guard !Task.isCancelled, let self else { return }
                paint(cached[files[index].change.path]?.highlights ?? [], from: start(of: index, in: document))
            }
            for index in queue {
                guard !Task.isCancelled, let self else { return }
                let file = files[index]
                let size = max(file.oldText?.utf16.count ?? 0, file.newText?.utf16.count ?? 0)
                guard size <= EditorView.highlightLimit,
                      let grammar = Grammar.id(forPath: file.change.path, text: file.newText ?? file.oldText ?? "")
                else { continue }
                let highlights = await Self.highlights(of: file, at: index, in: document, grammar: grammar)
                guard !Task.isCancelled, self.document == document else { return }
                colours[file.change.path] = (file, highlights)
                paint(highlights, from: start(of: index, in: document))
            }
        }
    }

    /// Each side is highlighted whole off the main thread, then laid onto the file's rows, counted from its file row.
    nonisolated static func highlights(of file: FileDiff, at index: Int, in document: DiffDocument, grammar: String) async -> [Highlight] {
        await Task.detached {
            guard let loaded = Grammar(id: grammar) else { return [] }
            let old = file.oldText.map { Highlighter(grammar: loaded, text: $0).highlights(in: NSRange(location: 0, length: ($0 as NSString).length)) }
            let new = file.newText.map { Highlighter(grammar: loaded, text: $0).highlights(in: NSRange(location: 0, length: ($0 as NSString).length)) }
            let start = document.starts[document.fileRows[index]]
            return DiffColours.highlights(
                for: document,
                file: index,
                old: DiffColours.ColouredText(highlights: old ?? [], text: file.oldText),
                new: DiffColours.ColouredText(highlights: new ?? [], text: file.newText),
            ).map { Highlight(range: NSRange(location: $0.range.location - start, length: $0.range.length), kind: $0.kind) }
        }.value
    }

    func paint(_ highlights: [Highlight], from start: Int) {
        guard let lower = highlights.map(\.range.location).min(), let upper = highlights.map({ NSMaxRange($0.range) }).max() else { return }
        rowsView.paintColours(over: NSRange(location: start + lower, length: upper - lower)) { layout in
            for highlight in highlights {
                let range = NSRange(location: highlight.range.location + start, length: highlight.range.length)
                layout.addTemporaryAttribute(.foregroundColor, value: style.colours.color(for: highlight.kind), forCharacterRange: range)
            }
        }
    }

    /// The files with a row on screen, or nil before the first layout.
    var filesOnScreen: ClosedRange<Int>? {
        guard let layout = textView.layoutManager, let container = textView.textContainer, !document.fileRows.isEmpty else { return nil }
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let shown = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        guard shown.length > 0 else { return nil }
        return document.file(at: shown.location) ... document.file(at: NSMaxRange(shown) - 1)
    }
}
