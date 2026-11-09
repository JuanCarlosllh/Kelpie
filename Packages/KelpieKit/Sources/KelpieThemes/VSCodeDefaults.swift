/// VS Code's own colours for what a theme leaves out, from microsoft/vscode 3c9f9614: editorColors.ts, editorColorRegistry.ts,
/// quickDiff.ts and terminalColorRegistry.ts. High contrast themes take the defaults of their mode.
struct VSCodeDefaults {
    let background: RGBA
    let foreground: RGBA
    let selection: RGBA
    let cursor: RGBA
    let lineHighlightBorder: RGBA
    let lineNumber: RGBA
    let ruler: RGBA
    let whitespace: RGBA
    let added: RGBA
    let modified: RGBA
    let error: RGBA
    let terminalForeground: RGBA

    static let dark = VSCodeDefaults(
        background: RGBA(0x1E1E1E), foreground: RGBA(0xBBBBBB), selection: RGBA(0x264F78), cursor: RGBA(0xAEAFAD),
        lineHighlightBorder: RGBA(0x282828), lineNumber: RGBA(0x858585), ruler: RGBA(0x5A5A5A), whitespace: RGBA(0xE3E4E2, alpha: 0x29),
        added: RGBA(0x487E02), modified: RGBA(0x1B81A8), error: RGBA(0xF14C4C), terminalForeground: RGBA(0xCCCCCC),
    )

    static let light = VSCodeDefaults(
        background: RGBA(0xFFFFFF), foreground: RGBA(0x333333), selection: RGBA(0xADD6FF), cursor: RGBA(0x000000),
        lineHighlightBorder: RGBA(0xEEEEEE), lineNumber: RGBA(0x237893), ruler: RGBA(0xD3D3D3), whitespace: RGBA(0x333333, alpha: 0x33),
        added: RGBA(0x48985D), modified: RGBA(0x2090D3), error: RGBA(0xE51400), terminalForeground: RGBA(0x333333),
    )
}
