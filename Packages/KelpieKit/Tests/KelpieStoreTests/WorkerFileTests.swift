import Foundation
import KelpieCore
import KelpieStore
import Testing

@MainActor
struct WorkerFileTests {
    private let url: URL

    init() throws {
        let root = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        url = root.appendingPathComponent("Kelpie/workers.json")
    }

    private let worker = OwnedWorker(
        session: SessionID(rawValue: "0123456789ab")!, project: "/src/app", worktree: "/work/app/acme-12-fix", branch: "ACME-12/fix",
        started: Date(timeIntervalSince1970: 1_800_000_000),
    )

    @Test func noFileMeansNoWorkers() {
        #expect(WorkerFile(url: url).load().isEmpty)
    }

    @Test func workersSavedByOneLaunchAreOwnedByTheNext() {
        var finished = worker
        finished.lastMessage = "Opened the pull request."
        finished.finished = Date(timeIntervalSince1970: 1_800_000_600)
        finished.workflow = "kit"
        finished.step = "review"
        finished.approval = PendingApproval(summary: "Open the pull request?", raised: Date(timeIntervalSince1970: 1_800_000_700))
        WorkerFile(url: url).save([finished])

        #expect(WorkerFile(url: url).load() == [finished])
    }

    @Test func aWorkerSavedBeforeItFinishedATurnLoadsWithoutAMessage() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let saved = #"{"version":1,"workers":[{"branch":"b","project":"/p","session":"0123456789ab","started":"2027-01-15T08:00:00Z","worktree":"/w"}]}"#
        try Data(saved.utf8).write(to: url)

        #expect(WorkerFile(url: url).load().first?.lastMessage == nil)
        #expect(WorkerFile(url: url).load().first?.step == nil)
        #expect(WorkerFile(url: url).load().first?.approval == nil)
        #expect(WorkerFile(url: url).load().count == 1)
    }

    @Test func anUnreadableFileStartsWithNoWorkers() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)

        #expect(WorkerFile(url: url).load().isEmpty)
    }

    @Test func theFileComesFromTheEnvironmentOrApplicationSupport() {
        #expect(WorkerFile.resolve(environment: ["KELPIE_WORKERS": "/x/w.json"], home: "/Users/a", variant: "debug").url.path == "/x/w.json")
        #expect(WorkerFile.resolve(environment: ["KELPIE_WORKERS": ""], home: "/Users/a", variant: "debug").url.path
            == "/Users/a/Library/Application Support/Kelpie/workers-debug.json")
    }
}
