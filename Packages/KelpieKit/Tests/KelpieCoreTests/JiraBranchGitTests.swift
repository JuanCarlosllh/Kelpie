import Foundation
@testable import KelpieCore
import Testing

struct JiraBranchGitTests {
    // Catches: a generated branch that git refuses, so worktree.create fails for a real Jira summary
    @Test(arguments: JiraNamingTests.hostileSummaries + ["Fix the login", "", "日本語"])
    func gitAcceptsEveryGeneratedBranch(summary: String) throws {
        let key = try #require(JiraIssueKey("ABC-1"))
        let name = JiraBranchName.make(key: key, summary: summary)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "check-ref-format", "refs/heads/\(name)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
