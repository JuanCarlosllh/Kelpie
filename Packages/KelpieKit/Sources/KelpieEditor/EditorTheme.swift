import AppKit
import KelpieCore

/// A theme's colours as its bundled file names them. The macOS themes have no file and take the system colours.
struct EditorTheme: Decodable, Equatable, Sendable {
    struct Colour: Decodable, Equatable, Sendable {
        let red: Double
        let green: Double
        let blue: Double

        init(from decoder: any Decoder) throws {
            let text = try decoder.singleValueContainer().decode(String.self)
            guard text.count == 7, text.hasPrefix("#"), let value = UInt32(text.dropFirst(), radix: 16) else {
                throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "\(text) is not #rrggbb"))
            }
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
        }

        /// The relative luminance of WCAG 2, for contrast checks.
        var luminance: Double {
            func linear(_ channel: Double) -> Double {
                channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        var color: NSColor {
            NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case dark, background, foreground, selection, cursor, currentLine, lineNumber, guide, invisible, added, removed, modified, syntax
    }

    static let required: [HighlightKind] = [.keyword, .string, .comment, .type, .function, .number, .property, .attribute]
    static let folder = Bundle.module.url(forResource: "editor-themes", withExtension: nil)

    let dark: Bool
    let background: Colour
    let foreground: Colour
    let selection: Colour
    let cursor: Colour
    let currentLine: Colour
    let lineNumber: Colour
    let guide: Colour
    let invisible: Colour
    let added: Colour
    let removed: Colour
    let modified: Colour
    let syntax: [String: Colour]

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dark = try container.decode(Bool.self, forKey: .dark)
        background = try container.decode(Colour.self, forKey: .background)
        foreground = try container.decode(Colour.self, forKey: .foreground)
        selection = try container.decode(Colour.self, forKey: .selection)
        cursor = try container.decode(Colour.self, forKey: .cursor)
        currentLine = try container.decode(Colour.self, forKey: .currentLine)
        lineNumber = try container.decode(Colour.self, forKey: .lineNumber)
        guide = try container.decode(Colour.self, forKey: .guide)
        invisible = try container.decode(Colour.self, forKey: .invisible)
        added = try container.decode(Colour.self, forKey: .added)
        removed = try container.decode(Colour.self, forKey: .removed)
        modified = try container.decode(Colour.self, forKey: .modified)
        syntax = try container.decode([String: Colour].self, forKey: .syntax)
        let missing = Self.required.filter { syntax[$0.rawValue] == nil }.map(\.rawValue)
        let unknown = syntax.keys.filter { HighlightKind(rawValue: $0) == nil }
        guard missing.isEmpty, unknown.isEmpty else {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: [CodingKeys.syntax], debugDescription: "missing \(missing), unknown \(unknown.sorted())",
            ))
        }
    }

    /// Kinds a file leaves out take the colour that the macOS palette gives them too.
    func colour(for kind: HighlightKind) -> Colour {
        if let own = syntax[kind.rawValue] { return own }
        return switch kind {
        case .constant: colour(for: .number)
        case .tag: colour(for: .keyword)
        case .heading, .link: colour(for: .function)
        default: foreground
        }
    }

    /// Nil for the macOS themes and for an id without a readable file, so the system colours apply.
    static func named(_ id: String, in folder: URL? = folder) -> EditorTheme? {
        guard id != TerminalThemes.macOSLight, id != TerminalThemes.macOSDark,
              let url = folder?.appendingPathComponent("\(id).json"), FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        do {
            return try JSONDecoder().decode(EditorTheme.self, from: Data(contentsOf: url))
        } catch {
            Log.editor.fault("Editor theme \(id, privacy: .public) is unreadable: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
