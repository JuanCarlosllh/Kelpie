import Foundation
import KelpieCore
@testable import KelpieEditor
import Testing

/// A save must leave the file exactly as the user typed it, with its mode and links, and never resurrect a folder that was removed.
struct TextFileTests {
    private let folder: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
    }

    private func file(_ name: String, _ data: Data) throws -> String {
        let path = "\(folder)/\(name)"
        try data.write(to: URL(filePath: path))
        return path
    }

    private func reading(_ path: String) -> TextFileError? {
        do {
            _ = try TextFile.read(path)
            return nil
        } catch {
            return error
        }
    }

    @Test func aNulInTheFirstBlockIsBinary() throws {
        let path = try file("image.bin", Data("PNG".utf8) + Data([0]) + Data("rest".utf8))

        #expect(reading(path) == .binary)
    }

    /// A click in the tree sends a binary to its default app, so the probe must agree with what `read` refuses.
    @Test func theProbeCallsBinaryExactlyWhatReadRefusesAsBinary() throws {
        let binary = try file("image.bin", Data("PNG".utf8) + Data([0]))
        let lateNul = try file("late.txt", Data(repeating: 0x61, count: TextFile.binaryProbe) + Data([0]))
        let text = try file("notes.txt", Data("plain\n".utf8))

        #expect(TextFile.isBinary(binary))
        #expect(!TextFile.isBinary(lateNul))
        #expect(!TextFile.isBinary(text))
        #expect(!TextFile.isBinary(folder + "/missing.txt"))
    }

    @Test func invalidUTF8IsRefused() throws {
        let path = try file("latin1.txt", Data([0x63, 0x61, 0x66, 0xE9, 0x0A]))

        #expect(reading(path) == .notUTF8)
    }

    @Test func aFileAboveTheLimitIsRefused() throws {
        let path = try file("big.txt", Data(repeating: 0x61, count: TextFile.limit + 1))

        #expect(reading(path) == .tooLarge)
    }

    @Test func aMissingFileIsReported() {
        #expect(reading("\(folder)/gone.txt") == .missing)
    }

    @Test func windowsLineEndingsAndNoFinalNewlineSurviveASave() throws {
        let bytes = Data("first\r\nsecond\r\nlast".utf8)
        let path = try file("crlf.txt", bytes)
        let read = try TextFile.read(path)

        try TextFile.write(read.text, to: path)

        #expect(try Data(contentsOf: URL(filePath: path)) == bytes)
    }

    @Test func aScriptStaysExecutable() throws {
        let path = try file("run.sh", Data("echo hi\n".utf8))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)

        try TextFile.write("echo bye\n", to: path)

        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        #expect(mode == 0o755)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "echo bye\n")
    }

    @Test func aSymlinkKeepsPointingAtTheSavedFile() throws {
        let target = try file("target.txt", Data("old\n".utf8))
        let link = "\(folder)/link.txt"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)

        try TextFile.write("new\n", to: link)

        #expect(try FileManager.default.attributesOfItem(atPath: link)[.type] as? FileAttributeType == .typeSymbolicLink)
        #expect(try String(contentsOfFile: target, encoding: .utf8) == "new\n")
    }

    @Test func savingIntoADeletedFolderCreatesNothing() throws {
        let gone = "\(folder)/worktree"
        try FileManager.default.createDirectory(atPath: gone, withIntermediateDirectories: false)
        let path = "\(gone)/main.swift"
        try Data("let a = 1\n".utf8).write(to: URL(filePath: path))
        try FileManager.default.removeItem(atPath: gone)

        #expect(throws: TextFileError.folderMissing) { try TextFile.write("let a = 2\n", to: path) }
        #expect(!FileManager.default.fileExists(atPath: gone))
    }

    @Test func aDeletedFileIsCreatedAgainInItsFolder() throws {
        let path = try file("notes.md", Data("a\n".utf8))
        try FileManager.default.removeItem(atPath: path)

        try TextFile.write("b\n", to: path)

        #expect(try String(contentsOfFile: path, encoding: .utf8) == "b\n")
    }
}
