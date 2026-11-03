import KelpieCore

@MainActor
public enum DocumentKinds {
    public static func all(changes: any ChangeReading, watcher: any FolderWatching) -> [any DocumentKind] {
        [FileKind(changes: changes), DiffKind(changes: changes), MarkdownKind(watcher: watcher)]
    }
}
