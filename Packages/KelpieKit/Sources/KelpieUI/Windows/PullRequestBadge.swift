import KelpieCore
import SwiftUI

/// The status glyph beside a branch. Resting on it shows the card, and a click opens the pull request.
/// VoiceOver gets both as row actions instead.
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
        .linkPointer()
        .background(CardAnchor(card: model.pullRequestCard, space: space))
        .onHover { inside in
            if inside { model.pullRequestCard.pointerEntered(glyph: space) } else { model.pullRequestCard.pointerLeft() }
        }
        .accessibilityHidden(true)
    }

    /// On a selected row the tint would sit on the accent colour, so the glyph takes the row's foreground.
    private var ink: AnyShapeStyle {
        guard prominence != .increased else { return AnyShapeStyle(.foreground) }
        return AnyShapeStyle(pullRequest.status.tint.color(isDark: colorScheme == .dark, increasedContrast: contrast == .increased))
    }
}

extension StatusTint {
    func color(isDark: Bool, increasedContrast: Bool) -> Color {
        let rgb = StatusPalette.foreground(self, isDark: isDark, increasedContrast: increasedContrast)
        return Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

extension PullRequest {
    /// A plain String, because a localized title would group the number by locale.
    var openTitle: String {
        "\(CommandDescriptor.openPullRequest.title) #\(number)"
    }
}
