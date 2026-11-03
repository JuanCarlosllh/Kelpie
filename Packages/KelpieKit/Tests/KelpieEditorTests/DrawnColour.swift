import AppKit

/// Theme colours are new dynamic objects, so tests match a colour by what it draws in light and dark mode.
@MainActor
func drawn(_ color: NSColor?) -> [NSColor?] {
    [NSAppearance.Name.aqua, .darkAqua].map { name in
        var resolved: NSColor?
        NSAppearance(named: name)?.performAsCurrentDrawingAppearance { resolved = color?.usingColorSpace(.sRGB) }
        return resolved
    }
}
