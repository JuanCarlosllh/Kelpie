import Foundation
import KelpieCore

/// GitHub's emoji shortcodes. `gh api emojis` maps each name to an image named by its code points.
enum GitHubEmoji {
    static let arguments = ["api", "emojis"]

    private static let keycap: Unicode.Scalar = "\u{20E3}"
    private static let presentation: Unicode.Scalar = "\u{FE0F}"
    private static let joiner = "\u{200D}"

    /// Custom images such as octocat have no character, so they drop out.
    static func table(_ output: String) throws(PullRequestError) -> [String: String] {
        guard let images = try? JSONDecoder().decode([String: String].self, from: Data(output.utf8)) else { throw .failed }
        return images.compactMapValues(character(fromImage:))
    }

    /// The image names drop the joiners and variation selectors, so a sequence or a text-style symbol gets them back.
    static func character(fromImage url: String) -> String? {
        guard let hex = url.firstMatch(of: /\/unicode\/([0-9a-f]+(?:-[0-9a-f]+)*)\.png/)?.1 else { return nil }
        var scalars = hex.split(separator: "-").compactMap { UInt32($0, radix: 16).flatMap(Unicode.Scalar.init) }
        guard !scalars.isEmpty else { return nil }
        if scalars.last == keycap, scalars.count == 2 { scalars.insert(presentation, at: 1) }
        let plain = String(String.UnicodeScalarView(scalars))
        if scalars.count == 1, !scalars[0].properties.isEmojiPresentation { return plain + String(presentation) }
        if plain.count == 1 { return plain }
        let joined = scalars.map(String.init).joined(separator: joiner)
        return joined.count == 1 ? joined : plain
    }

    static func shortcodes(in text: String) -> Set<String> {
        Set(text.matches(of: /:([a-z0-9_+\-]+):/).map { String($0.1) })
    }
}
