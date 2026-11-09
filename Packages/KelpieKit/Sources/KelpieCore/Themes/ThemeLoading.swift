/// Finds a theme's colours by its id. Nil for the macOS themes and for an id without a readable theme.
public protocol ThemeLoading: Sendable {
    func colours(of id: String) -> ThemeColours?
}
