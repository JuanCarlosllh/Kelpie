import KelpieCore
import SwiftUI

/// The status glyph beside a branch. A click opens the pull request; VoiceOver gets it as a row action instead.
struct PullRequestBadge: View {
    let pullRequest: PullRequest
    let space: Space
    let model: WorkspaceModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        Button {
            model.run(.openPullRequest, ["space": space.argument])
        } label: {
            StatusGlyphView(glyph: pullRequest.status.glyph)
                .frame(width: 14, height: 14)
                .foregroundStyle(ink)
        }
        .buttonStyle(.borderless)
        .help(pullRequest.tooltip)
        .accessibilityHidden(true)
    }

    /// On a selected row the tint would sit on the accent colour, so the glyph takes the row's foreground.
    private var ink: AnyShapeStyle {
        guard prominence != .increased else { return AnyShapeStyle(.foreground) }
        let rgb = StatusPalette.foreground(pullRequest.status.tint, isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
        return AnyShapeStyle(Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue))
    }
}

extension PullRequest {
    /// A plain String, because a localized title would group the number by locale.
    var openTitle: String {
        "\(CommandDescriptor.openPullRequest.title) #\(number)"
    }

    var tooltip: String {
        "#\(number) · \(status.label)\n\(title)"
    }
}
