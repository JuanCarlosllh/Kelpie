import KelpieCore
import Testing

struct WorktreeSparseRequestTests {
    @Test func withoutSparseTheCheckoutIsFull() throws {
        #expect(try WorktreeRequest(arguments: ["name": "x"]).checkout == .full)
    }

    // Catches: a folder with a space split in two, or a trailing slash that git reads as another folder
    @Test func sparseListsOneFolderPerLine() throws {
        let request = try WorktreeRequest(arguments: ["name": "x", "sparse": "src/my app\n /docs/ \r\n\nsrc/my app\n"])

        #expect(request.checkout == .sparse(["src/my app", "docs"]))
    }

    @Test func anExistingBranchCanBeSparse() throws {
        let request = try WorktreeRequest(arguments: ["existing": "origin/topic", "sparse": "docs"])

        #expect(request.source == .existing("origin/topic"))
        #expect(request.checkout == .sparse(["docs"]))
    }

    @Test(arguments: [
        (" \n\n", "the sparse folder list is empty"),
        ("src\n../secrets", "the sparse folder ../secrets is not a folder of the repository"),
        ("src/./lib", "the sparse folder src/./lib is not a folder of the repository"),
    ])
    func badSparseFoldersAreRejected(sparse: String, reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try WorktreeRequest(arguments: ["name": "x", "sparse": sparse]) }
    }
}
