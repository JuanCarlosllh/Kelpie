/// A theme's colours drawn opaque over its background, as the editor and Ghostty use them.
public struct ThemeColours: Equatable, Sendable {
    public struct Terminal: Equatable, Sendable {
        public let background: RGB
        public let foreground: RGB
        public let cursor: RGB
        public let selection: RGB
        /// The sixteen ANSI colours, normal then bright.
        public let palette: [RGB]

        public init(background: RGB, foreground: RGB, cursor: RGB, selection: RGB, palette: [RGB]) {
            self.background = background
            self.foreground = foreground
            self.cursor = cursor
            self.selection = selection
            self.palette = palette
        }
    }

    public let isDark: Bool
    public let background: RGB
    public let foreground: RGB
    public let selection: RGB
    public let cursor: RGB
    public let currentLine: RGB
    public let lineNumber: RGB
    public let guide: RGB
    public let invisible: RGB
    public let added: RGB
    public let removed: RGB
    public let modified: RGB
    /// Keyed by the raw value of the editor's highlight kinds. A kind the theme leaves out is absent.
    public let syntax: [String: RGB]
    public let terminal: Terminal?

    public init(
        isDark: Bool, background: RGB, foreground: RGB, selection: RGB, cursor: RGB, currentLine: RGB, lineNumber: RGB, guide: RGB,
        invisible: RGB, added: RGB, removed: RGB, modified: RGB, syntax: [String: RGB], terminal: Terminal?,
    ) {
        self.isDark = isDark
        self.background = background
        self.foreground = foreground
        self.selection = selection
        self.cursor = cursor
        self.currentLine = currentLine
        self.lineNumber = lineNumber
        self.guide = guide
        self.invisible = invisible
        self.added = added
        self.removed = removed
        self.modified = modified
        self.syntax = syntax
        self.terminal = terminal
    }
}
