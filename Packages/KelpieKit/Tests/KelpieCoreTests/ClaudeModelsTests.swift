import Foundation
import KelpieCore
import Testing

/// The start form's Model field offers what `claude --model` takes: its aliases, then the models the user ran lately.
struct ClaudeModelsTests {
    private let hour = Date(timeIntervalSince1970: 3600)

    private func use(_ model: String, _ tokens: Int) -> TokenUse {
        TokenUse(hour: hour, folder: "/w", model: model, tokens: tokens)
    }

    @Test func withoutRecentUseTheFormOffersTheAliases() {
        #expect(ClaudeModels.suggestions(recent: []) == ["opus", "sonnet", "haiku", "opusplan", "sonnet[1m]"])
    }

    @Test func recentModelsFollowTheAliasesMostUsedFirstAndOnce() {
        let recent = [use("claude-sonnet-5-5", 10), use("claude-opus-5-5", 30), use("claude-sonnet-5-5", 25), use("<synthetic>", 99)]

        #expect(ClaudeModels.suggestions(recent: recent).suffix(2) == ["claude-sonnet-5-5", "claude-opus-5-5"])
    }

    @Test func onlyAFewRecentModelsShow() {
        let recent = (1 ... 9).map { use("claude-model-\($0)", $0) }

        #expect(ClaudeModels.suggestions(recent: recent).count == ClaudeModels.aliases.count + ClaudeModels.recentCount)
    }
}
