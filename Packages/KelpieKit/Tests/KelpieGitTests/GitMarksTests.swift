import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitMarksTests {
    private let fixture: GitFixture
    private let git: GitChanges

    init() throws {
        fixture = try GitFixture()
        git = fixture.changes
    }

    @Test func theBaseIsTheFileWhereTheBranchLeftMain() async throws {
        let repo = try fixture.repository()
        try fixture.commit("one\nTWO\n", to: "a.txt", in: repo)

        #expect(try await git.base(ofFile: "\(repo)/a.txt") == "one\ntwo\n")
    }

    @Test func aRenamedFileTakesTheBaseOfItsOldPath() async throws {
        let repo = try fixture.repository()
        try fixture.run("mv", "a.txt", "b.txt", in: repo)
        try fixture.run("commit", "-q", "-m", "rename", in: repo)

        #expect(try await git.base(ofFile: "\(repo)/b.txt") == "one\ntwo\n")
    }

    @Test func aFileTheBranchAddedHasNoBase() async throws {
        let repo = try fixture.repository()
        try fixture.commit("new\n", to: "new.txt", in: repo)
        try fixture.write("draft\n", to: "draft.txt", in: repo)

        #expect(try await git.base(ofFile: "\(repo)/new.txt") == nil)
        #expect(try await git.base(ofFile: "\(repo)/draft.txt") == nil)
    }

    @Test func aFileOutsideARepositoryHasNoMarks() async throws {
        try fixture.write("x\n", to: "loose.txt", in: fixture.folder)

        await #expect(throws: ChangeError.notRepository) { try await git.base(ofFile: "\(fixture.folder)/loose.txt") }
    }

    /// The buffer goes to git on stdin, so marks follow typing that is not saved yet.
    @Test func theMarksCompareTheBaseWithTheBuffer() async throws {
        let marks = try await git.marks(between: "one\ntwo\nthree\n", and: "one\nTWO\nthree\nfour\n")

        #expect(marks == [
            LineMark(kind: .changed, line: 2, count: 1, oldLines: ["two"]),
            LineMark(kind: .added, line: 4, count: 1, oldLines: []),
        ])
    }

    @Test func anUnchangedBufferHasNoMarks() async throws {
        #expect(try await git.marks(between: "same\n", and: "same\n").isEmpty)
    }
}
