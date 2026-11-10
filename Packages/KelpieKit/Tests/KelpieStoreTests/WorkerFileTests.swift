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
        WorkerFile(url: url).save([worker])

        #expect(WorkerFile(url: url).load() == [worker])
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
