import KelpieCore
import Testing

struct FileNamesTests {
    @Test func aNewFileIsUntitledThenNumberedFromTwo() {
        #expect(FileNames.untitled(isFolder: false) { _ in false } == "untitled")
        #expect(FileNames.untitled(isFolder: false) { ["untitled"].contains($0) } == "untitled 2")
        #expect(FileNames.untitled(isFolder: false) { ["untitled", "untitled 2"].contains($0) } == "untitled 3")
    }

    @Test func aNewFolderIsAnUntitledFolder() {
        #expect(FileNames.untitled(isFolder: true) { _ in false } == "untitled folder")
        #expect(FileNames.untitled(isFolder: true) { ["untitled folder"].contains($0) } == "untitled folder 2")
    }

    @Test func aCopyKeepsTheExtensionAfterTheWordCopy() {
        #expect(FileNames.copy(of: "notes.md", isFolder: false) { _ in false } == "notes copy.md")
        #expect(FileNames.copy(of: "notes.md", isFolder: false) { ["notes copy.md"].contains($0) } == "notes copy 2.md")
        #expect(FileNames.copy(of: "Makefile", isFolder: false) { _ in false } == "Makefile copy")
        #expect(FileNames.copy(of: ".env", isFolder: false) { _ in false } == ".env copy")
        #expect(FileNames.copy(of: "archive.tar.gz", isFolder: false) { _ in false } == "archive.tar copy.gz")
    }

    @Test func theStemDropsOnlyTheLastExtensionOfAFile() {
        #expect(FileNames.stem(of: "archive.tar.gz", isFolder: false) == "archive.tar")
        #expect(FileNames.stem(of: ".env", isFolder: false) == ".env")
        #expect(FileNames.stem(of: "Kelpie.app", isFolder: true) == "Kelpie.app")
    }

    @Test func aFolderCopyNeverSplitsAnExtension() {
        #expect(FileNames.copy(of: "Kelpie.app", isFolder: true) { _ in false } == "Kelpie.app copy")
        #expect(FileNames.copy(of: "src", isFolder: true) { ["src copy"].contains($0) } == "src copy 2")
    }

    @Test func copyingACopyNumbersItAsFinderDoes() {
        #expect(FileNames.copy(of: "notes copy.md", isFolder: false) { ["notes copy.md"].contains($0) } == "notes copy 2.md")
        #expect(FileNames.copy(of: "notes copy 2.md", isFolder: false) { ["notes copy.md", "notes copy 2.md"].contains($0) } == "notes copy 3.md")
        #expect(FileNames.copy(of: "copy", isFolder: true) { _ in false } == "copy copy")
    }

    @Test func aFreeNameWithDotsAndSpacesPasses() throws {
        try FileNames.check("my notes.v2.md") { _ in false }
        try FileNames.check(".gitignore") { _ in false }
    }

    @Test(arguments: [
        ("", FileChangeError.emptyName),
        ("   ", .emptyName),
        ("a/b", .slashInName),
        ("/", .slashInName),
        (".", .reservedName(".")),
        ("..", .reservedName("..")),
        ("notes.md", .nameTaken("notes.md")),
    ])
    func aNameThatCannotBeUsedIsRefused(name: String, error: FileChangeError) {
        #expect(throws: error) { try FileNames.check(name) { $0 == "notes.md" } }
    }

    @Test func eachRefusalSaysWhatIsWrong() {
        #expect(FileChangeError.emptyName.description == "the name is empty")
        #expect(FileChangeError.slashInName.description == "a name cannot contain a slash")
        #expect(FileChangeError.reservedName("..").description == ".. is not a valid name")
        #expect(FileChangeError.nameTaken("notes.md").description == "notes.md already exists in this folder")
        #expect(FileChangeError.missing("/src/notes.md").description == "/src/notes.md no longer exists")
    }
}
