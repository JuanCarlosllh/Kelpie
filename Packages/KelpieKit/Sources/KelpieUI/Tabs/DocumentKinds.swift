import KelpieCore

@MainActor
public enum DocumentKinds {
    public static func all(changes: any ChangeReading) -> [any DocumentKind] {
        [FileKind(), DiffKind(changes: changes)]
    }
}
