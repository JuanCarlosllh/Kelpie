import KelpieCore

@MainActor
public enum DocumentKinds {
    public static func all(changes: any ChangeReading, watcher: any FolderWatching, widths: MarkdownWidths) -> [any DocumentKind] {
        [FileKind(changes: changes), DiffKind(changes: changes), MarkdownKind(watcher: watcher, widths: widths)]
    }
}
