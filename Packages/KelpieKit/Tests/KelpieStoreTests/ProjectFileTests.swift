import Foundation
import KelpieCore
import KelpieStore
import Testing

@MainActor
struct ProjectFileTests {
    private let folder: URL
    private let url: URL
    private let saved = SavedWorkspace(
        lastProjectID: 2,
        projects: [Project(id: ProjectID(rawValue: 2), name: "kelpie", folder: "/work/kelpie")],
        selectedProject: ProjectID(rawValue: 2),
    )

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        url = folder.appendingPathComponent("Kelpie/projects.json")
    }

    private func asides() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
            .filter { $0.hasPrefix("projects.json.corrupt-") }
    }

    @Test func projectsAndSelectionSurviveARelaunch() throws {
        try ProjectFile(url: url).save(saved)

        #expect(ProjectFile(url: url).load() == saved)
    }

    @Test func aProjectColorSurvivesARelaunch() throws {
        var colored = saved
        colored.projects = [Project(id: ProjectID(rawValue: 2), name: "kelpie", folder: "/work/kelpie", color: .teal)]
        try ProjectFile(url: url).save(colored)

        #expect(ProjectFile(url: url).load() == colored)
    }

    @Test func aFirstLaunchHasNoProjects() {
        #expect(ProjectFile(url: url).load() == SavedWorkspace())
    }

    @Test func aProjectListSavedBeforeWorktreesStillLoads() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"lastProjectID":2,"projects":[{"folder":"/work/kelpie","id":2,"name":"kelpie"}],"selectedProject":2}"#.utf8).write(to: url)

        #expect(ProjectFile(url: url).load() == saved)
    }

    @Test func aCorruptFileIsKeptAsideSoTheUserCanRecoverIt() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)

        #expect(ProjectFile(url: url).load() == SavedWorkspace())

        let aside = try #require(asides().first)
        #expect(try String(contentsOf: url.deletingLastPathComponent().appendingPathComponent(aside), encoding: .utf8) == "not json")
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aCorruptFileThatCannotBeMovedIsNeverOverwritten() throws {
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path) }
        let store = ProjectFile(url: url)

        #expect(store.load() == SavedWorkspace())
        #expect(throws: ProjectStoreError.readOnly) { try store.save(saved) }
        #expect(try Data(contentsOf: url) == Data("not json".utf8))
    }

    @Test func aFailedSaveLeavesTheWorkspaceUnchanged() throws {
        let blocker = folder.appendingPathComponent("file")
        try Data().write(to: blocker)
        let store = ProjectFile(url: blocker.appendingPathComponent("projects.json"))
        var current = Workspace()
        var next = current
        next.add(folder: "/work/kelpie")

        #expect(throws: ProjectStoreError.saveFailed) { try store.commit(next, to: &current) }
        #expect(current == Workspace())
    }

    @Test func tabChangesDoNotWriteTheFile() throws {
        let store = ProjectFile(url: url)
        var current = Workspace()
        var next = current
        next.attach(TerminalID(rawValue: 1), to: .scratchpad)

        try store.commit(next, to: &current)

        #expect(current == next)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func eachCheckoutAndVariantGetsItsOwnFile() {
        let home = "/Users/me"

        #expect(ProjectFile.resolve(environment: ["KELPIE_PROJECTS": "/tmp/p.json"], home: home, variant: "debug").url.path == "/tmp/p.json")
        #expect(
            ProjectFile.resolve(environment: ["KELPIE_PROJECTS": ""], home: home, variant: "debug").url.path
                == "/Users/me/Library/Application Support/Kelpie/projects-debug.json",
        )
        #expect(ProjectFile.resolve(environment: [:], home: home, variant: "release").url.lastPathComponent == "projects-release.json")
    }
}
