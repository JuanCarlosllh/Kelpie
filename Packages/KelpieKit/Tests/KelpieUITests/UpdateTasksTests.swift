import Foundation
import KelpieCore
@testable import KelpieUI
import Synchronization
import Testing

/// Offers one release, staged into a folder of its own, and counts what it was asked.
private final class FakeReleases: UpdateSource {
    let release: SemanticVersion
    let stages = Mutex(0)

    init(_ release: SemanticVersion) {
        self.release = release
    }

    func latest(newerThan current: SemanticVersion) async throws(UpdateError) -> AvailableUpdate? {
        release > current ? AvailableUpdate(version: release, download: URL(string: "https://github.com/z.zip")!, size: 1, sha256: "") : nil
    }

    func stage(_ update: AvailableUpdate) async throws(UpdateError) -> StagedUpdate {
        stages.withLock { $0 += 1 }
        let folder = FileManager.default.temporaryDirectory.appending(path: "kelpie-staged-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder.appending(path: "Kelpie.app"), withIntermediateDirectories: true)
        return StagedUpdate(version: update.version, app: folder.appending(path: "Kelpie.app"))
    }
}

private final class FakeInstaller: UpdateInstalling {
    let installs = Mutex<[Bool]>([])
    let fails: Bool

    init(fails: Bool = false) {
        self.fails = fails
    }

    func install(_: StagedUpdate, inBackground: Bool) throws(UpdateError) {
        if fails { throw .cannotInstall("no helper") }
        installs.withLock { $0.append(inBackground) }
    }
}

@MainActor
private final class Quits {
    var count = 0
}

@MainActor
struct UpdateTasksTests {
    private let current = SemanticVersion(major: 0, minor: 1, patch: 0)
    private let release = SemanticVersion(major: 0, minor: 2, patch: 0)

    private func tasks(
        _ source: FakeReleases, _ installer: FakeInstaller, automatic: Bool = true, unsaved: Bool = false,
        presence: UpdateTasks.Presence = .init(isActive: true, inputIdle: 600),
    ) -> (UpdateTasks, Quits) {
        let tasks = UpdateTasks()
        let quits = Quits()
        tasks.quit = { quits.count += 1 }
        tasks.presence = { presence }
        tasks.start(source: source, installer: installer, current: current, isAutomatic: { automatic }, hasUnsavedEdits: { unsaved }, polls: false)
        return (tasks, quits)
    }

    @Test func aCheckStagesTheReleaseOnceAndTheNextFindsNothingNewer() async throws {
        let source = FakeReleases(release)
        let (tasks, _) = tasks(source, FakeInstaller())
        #expect(try await tasks.check()?.version == release)
        #expect(try await tasks.check()?.version == release)
        #expect(source.stages.withLock { $0 } == 1)
    }

    @Test func anIdleKelpieRestartsIntoTheStagedUpdate() async {
        let installer = FakeInstaller()
        let (tasks, quits) = tasks(FakeReleases(release), installer)
        await tasks.tick()
        #expect(installer.installs.withLock { $0 } == [false])
        #expect(quits.count == 1)
    }

    @Test func kelpieInTheBackgroundRestartsBehindOnceAwayLongEnough() async {
        let installer = FakeInstaller()
        let (tasks, quits) = tasks(FakeReleases(release), installer, presence: .init(isActive: false, inputIdle: 0))
        await tasks.tick(date: .now + 60)
        #expect(quits.count == 0)
        await tasks.tick(date: .now + RestartRule.idleBehind + 1)
        #expect(installer.installs.withLock { $0 } == [true])
    }

    @Test func unsavedEditsOrTheSettingOffKeepKelpieRunning() async {
        let unsaved = tasks(FakeReleases(release), FakeInstaller(), unsaved: true)
        await unsaved.0.tick()
        #expect(unsaved.0.staged?.version == release)
        #expect(unsaved.1.count == 0)
        let manual = tasks(FakeReleases(release), FakeInstaller(), automatic: false)
        await manual.0.tick()
        #expect(manual.0.staged == nil)
        #expect(manual.1.count == 0)
    }

    @Test func anInstallThatCannotStartDropsTheUpdateAndKeepsKelpieRunning() async throws {
        let (tasks, quits) = tasks(FakeReleases(release), FakeInstaller(fails: true))
        try await tasks.check()
        #expect(throws: UpdateError.cannotInstall("no helper")) { try tasks.restart(inBackground: false) }
        #expect(tasks.staged == nil)
        #expect(quits.count == 0)
    }

    @Test func aCopyThatCannotUpdateSaysWhy() async {
        let tasks = UpdateTasks()
        tasks.unavailable = .unavailable("a debug build does not update itself")
        await #expect(throws: UpdateError.unavailable("a debug build does not update itself")) { try await tasks.check() }
    }
}
