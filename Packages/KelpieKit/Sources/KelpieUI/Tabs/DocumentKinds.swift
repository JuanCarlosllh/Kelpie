@MainActor
public enum DocumentKinds {
    public static var all: [any DocumentKind] {
        [FileKind()]
    }
}
