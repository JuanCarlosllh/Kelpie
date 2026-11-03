import Foundation
import KelpieCore
@testable import KelpieEditor
import Testing

/// Every theme the settings offer must load, or picking it silently shows the macOS colours instead.
struct EditorThemeTests {
    private static let bundled = EditorThemes.ids.filter { $0 != TerminalThemes.macOSLight && $0 != TerminalThemes.macOSDark }

    private static func contrast(_ first: EditorTheme.Colour, _ second: EditorTheme.Colour) -> Double {
        (max(first.luminance, second.luminance) + 0.05) / (min(first.luminance, second.luminance) + 0.05)
    }

    @Test func everyThemeOfTheSettingsButMacOSHasAFile() {
        #expect(Self.bundled.count == 20)
    }

    @Test(arguments: bundled)
    func theThemeLoadsWithEveryRequiredKind(id: String) throws {
        let theme = try #require(EditorTheme.named(id))

        for kind in EditorTheme.required {
            #expect(theme.syntax[kind.rawValue] != nil, "\(id) has no \(kind.rawValue)")
        }
        #expect(theme.syntax.keys.allSatisfy { HighlightKind(rawValue: $0) != nil }, "\(id) names an unknown kind")
    }

    /// The dark flag picks the slot a theme suits, so a wrong flag puts dark text on a dark background.
    @Test(arguments: bundled)
    func theBackgroundMatchesTheDarkFlagAndTheTextReadsOnIt(id: String) throws {
        let theme = try #require(EditorTheme.named(id))

        #expect((theme.background.luminance < theme.foreground.luminance) == theme.dark)
        #expect(Self.contrast(theme.foreground, theme.background) >= 4.5, "\(id)")
    }

    @Test func theMacOSThemesAndAnUnknownIdHaveNoFileSoTheSystemColoursApply() {
        #expect(EditorTheme.named(TerminalThemes.macOSLight) == nil)
        #expect(EditorTheme.named(TerminalThemes.macOSDark) == nil)
        #expect(EditorTheme.named("no-such-theme") == nil)
    }

    @Test func aKindAFileLeavesOutTakesTheColourOfTheKindItGroupsWith() throws {
        let theme = try #require(EditorTheme.named("dracula"))

        #expect(theme.colour(for: .heading) == theme.colour(for: .function))
        #expect(theme.colour(for: .variable) == theme.foreground)
    }

    @Test func aFileWithoutARequiredKindDoesNotLoad() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("themes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = try String(contentsOf: #require(EditorTheme.folder).appendingPathComponent("nord.json"), encoding: .utf8)
        try source.replacingOccurrences(of: "\"keyword\"", with: "\"keywords\"").write(
            to: folder.appendingPathComponent("nord.json"), atomically: true, encoding: .utf8,
        )

        #expect(EditorTheme.named("nord", in: folder) == nil)
    }
}
