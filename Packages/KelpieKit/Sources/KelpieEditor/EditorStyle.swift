import AppKit
import KelpieCore
import KelpieThemes

/// The fonts, line metrics and colours that file tabs and reviews draw with, built once from the settings.
@MainActor
public struct EditorStyle {
    public let settings: EditorSettings
    let font: NSFont
    let gutterFont: NSFont
    let paragraph: NSParagraphStyle
    /// Lifts the glyphs by half the extra height, so a taller line keeps its text in the middle.
    let lift: CGFloat
    let advance: CGFloat
    let colours: EditorColours
    let diff: DiffPalette

    public init(settings: EditorSettings = EditorSettings(), themes: any ThemeLoading = ThemeLibrary.bundled) {
        self.settings = settings
        let size = settings.fontSize
        let base = settings.fontFamily.flatMap { NSFontManager.shared.font(withFamily: $0, traits: [], weight: 5, size: size) }
            ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        font = settings.usesLigatures ? base : Self.withoutContextualAlternates(base)
        gutterFont = .monospacedDigitSystemFont(ofSize: (size * 11 / 13).rounded(), weight: .regular)
        advance = ("0" as NSString).size(withAttributes: [.font: font]).width
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = []
        paragraph.defaultTabInterval = CGFloat(settings.tabWidth) * advance
        let natural = NSLayoutManager().defaultLineHeight(for: font)
        if settings.lineHeight != 1 {
            paragraph.minimumLineHeight = (natural * settings.lineHeight).rounded()
            paragraph.maximumLineHeight = paragraph.minimumLineHeight
        }
        // TextKit cuts a shorter line from above the text and ignores a negative offset, so only a taller line lifts.
        lift = settings.lineHeight > 1 ? (paragraph.minimumLineHeight - natural) / 2 : 0
        self.paragraph = paragraph
        colours = EditorColours(light: settings.lightTheme, dark: settings.darkTheme, themes: themes)
        diff = DiffPalette(colours: colours)
    }

    /// Whether text laid out in the other style takes another place in this one.
    func relayouts(from other: EditorStyle) -> Bool {
        let (new, old) = (settings, other.settings)
        return new.fontFamily != old.fontFamily || new.fontSize != old.fontSize || new.lineHeight != old.lineHeight
            || new.usesLigatures != old.usesLigatures || new.tabWidth != old.tabWidth || new.wrapsLines != old.wrapsLines
    }

    var attributes: [NSAttributedString.Key: Any] {
        [.font: font, .paragraphStyle: paragraph, .baselineOffset: lift, .ligature: settings.usesLigatures ? 1 : 0]
    }

    /// Programming ligatures such as those of Fira Code are contextual alternates, which the ligature attribute leaves on.
    private static func withoutContextualAlternates(_ font: NSFont) -> NSFont {
        let off: [[NSFontDescriptor.FeatureKey: Int]] = [[.typeIdentifier: kContextualAlternatesType, .selectorIdentifier: kContextualAlternatesOffSelector]]
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: off]), size: font.pointSize) ?? font
    }
}
