import Foundation
import KelpieCore
import KelpieGit
@testable import KelpieUI
import Testing

/// A real `gh` stand-in that counts its calls and answers slowly, so a request is still running when the next sync comes.
@MainActor
struct PullRequestTasksTests {
    private static let reply = #"{"data":{"node":{"id":"__ID__","commits":{"nodes":[]},"latestOpinionatedReviews":{"nodes":[]},"#
        + #""reviewRequests":{"nodes":[{"requestedReviewer":{"__typename":"Team","slug":"platform"}}]},"#
        + #""reviewThreads":{"totalCount":0,"nodes":[]},"comments":{"totalCount":0,"nodes":[]},"reviews":{"nodes":[]}}}}"#

    private let folder: String
    private let tasks: PullRequestTasks

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = temporary.path
        try FileManager.default.createDirectory(atPath: "\(folder)/bin", withIntermediateDirectories: true)
        try Self.reply.write(toFile: "\(folder)/reply.json", atomically: true, encoding: .utf8)
        let script = """
        #!/bin/sh
        for argument; do id="${argument#id=}"; done
        echo "$id" >> '\(folder)/calls'
        sleep 0.6
        sed "s/__ID__/$id/" '\(folder)/reply.json'

        """
        try script.write(toFile: "\(folder)/bin/gh", atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(folder)/bin/gh")
        let environment = ["PATH": "\(folder)/bin:/usr/bin:/bin", "HOME": folder]
        tasks = PullRequestTasks(finder: GitHubPullRequests { environment })
    }

    private var calls: Int {
        ((try? String(contentsOfFile: "\(folder)/calls", encoding: .utf8)) ?? "").split(separator: "\n").count
    }

    private func settle(until condition: () -> Bool) async {
        for _ in 0 ..< 50 where !condition() {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// `sync()` runs on every terminal change, so a sync while gh answers must not cancel it.
    @Test func aSyncDuringTheRequestLetsItFinish() async {
        tasks.scheduleActivity(of: "PR_7")
        await settle { calls == 1 }

        tasks.scheduleActivity(of: "PR_7")
        await settle { tasks.activities.activities["PR_7"] != nil || tasks.activities.errors["PR_7"] != nil }

        #expect(tasks.activities.errors["PR_7"] == nil)
        #expect(tasks.activities.activities["PR_7"]?.requested == ["platform"])
    }

    /// Switching space while gh answers still keeps the answer for when the user comes back.
    @Test func switchingDuringTheRequestStillCachesIt() async {
        tasks.scheduleActivity(of: "PR_7")
        await settle { calls == 1 }

        tasks.scheduleActivity(of: "PR_8")
        await settle { tasks.activities.activities["PR_8"] != nil || tasks.activities.errors["PR_8"] != nil }

        #expect(tasks.activities.errors["PR_7"] == nil)
        #expect(tasks.activities.activities["PR_7"] != nil)
        #expect(tasks.activities.activities["PR_8"] != nil)
    }

    @Test func leavingDuringTheSettleAsksNothing() async throws {
        tasks.scheduleActivity(of: "PR_7")
        tasks.scheduleActivity(of: nil)

        try await Task.sleep(for: .milliseconds(800))

        #expect(calls == 0)
    }

    @Test func repeatedSyncsDuringTheSettleAskOnce() async {
        for _ in 0 ..< 3 {
            tasks.scheduleActivity(of: "PR_7")
            try? await Task.sleep(for: .milliseconds(50))
        }
        await settle { tasks.activities.activities["PR_7"] != nil }
        tasks.scheduleActivity(of: "PR_7")
        try? await Task.sleep(for: .milliseconds(500))

        #expect(calls == 1)
    }
}
