import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

/// Reviews hide or show context as the settings ask, and a whitespace setting must never cost the patch that git apply takes.
struct GitReviewOptionsTests {
    private static let numbers = (1 ... 20).map { "line \($0)\n" }.joined()
    private let fixture: GitFixture

    init() throws {
        fixture = try GitFixture()
    }

    private func review(_ repo: String, _ options: DiffOptions) async throws -> ScopeReview {
        try await fixture.changes.review(of: DiffTarget(root: repo, scope: .uncommitted), options: options)
    }

    private func file(_ path: String, in review: ScopeReview) throws -> FileDiff {
        try #require(review.files.first { $0.change.path == path })
    }

    private func lines(of hunks: [Hunk]) -> [String] {
        hunks.flatMap(\.lines).map { line in
            switch line.kind {
            case .added: "+\(line.text)"
            case .removed: "-\(line.text)"
            case .context: " \(line.text)"
            }
        }
    }

    private func hunks(of body: DiffBody) -> [Hunk] {
        guard case let .hunks(hunks) = body else { return [] }
        return hunks
    }

    @Test func contextLinesSetHowManyUnchangedLinesSurroundAChange() async throws {
        let repo = try fixture.repository()
        try fixture.commit(Self.numbers, to: "a.txt", in: repo)
        try fixture.write(Self.numbers.replacingOccurrences(of: "line 10\n", with: "line ten\n"), to: "a.txt", in: repo)

        let one = try await file("a.txt", in: review(repo, DiffOptions(contextLines: 1, ignoresWhitespace: false)))
        let five = try await file("a.txt", in: review(repo, DiffOptions(contextLines: 5, ignoresWhitespace: false)))

        #expect(lines(of: hunks(of: one.body)) == [" line 9", "-line 10", "+line ten", " line 11"])
        #expect(lines(of: hunks(of: five.body)).count == 12)
        #expect(one.patchHunks == nil)
    }

    @Test func ignoringWhitespaceLeavesOnlyRealChangesAndKeepsTheWholePatch() async throws {
        let repo = try fixture.repository()
        try fixture.commit("func a() {\n    run()\n}\n", to: "code.swift", in: repo)
        try fixture.commit("one\ntwo\n", to: "plain.txt", in: repo)
        try fixture.write("func a() {\n    if ready {\n        run()\n    }\n}\n", to: "code.swift", in: repo)
        try fixture.write("one\n  two\n", to: "plain.txt", in: repo)

        let review = try await review(repo, DiffOptions(contextLines: 3, ignoresWhitespace: true))

        let code = try file("code.swift", in: review)
        let changed = lines(of: hunks(of: code.body)).filter { !$0.hasPrefix(" ") }
        #expect(changed.count == 2 && changed.contains("+    if ready {") && changed.allSatisfy { $0.hasPrefix("+") })
        #expect(lines(of: code.patchHunks ?? []).contains("-    run()"))
        let plain = try file("plain.txt", in: review)
        #expect(plain.body == .whitespaceOnly)
        #expect(lines(of: plain.patchHunks ?? []) == [" one", "-two", "+  two"])
    }

    @Test func oneFileAloneTakesTheSameOptions() async throws {
        let repo = try fixture.repository()
        try fixture.commit("one\ntwo\n", to: "plain.txt", in: repo)
        try fixture.write("one\n  two\n", to: "plain.txt", in: repo)

        let alone = try await fixture.changes.diff(
            of: "plain.txt", in: DiffTarget(root: repo, scope: .uncommitted), options: DiffOptions(contextLines: 3, ignoresWhitespace: true),
        )

        #expect(alone.body == .whitespaceOnly)
        #expect(lines(of: alone.patchHunks ?? []) == [" one", "-two", "+  two"])
    }
}
