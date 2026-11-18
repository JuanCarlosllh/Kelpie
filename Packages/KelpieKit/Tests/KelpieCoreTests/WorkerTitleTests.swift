@testable import KelpieCore
import Testing

struct WorkerTitleTests {
    @Test func aWorkerWithAnIssueLeadsWithItsKeyAndSummaryAndKeepsTheBranch() {
        let title = WorkerTitle(branch: "kel-142-retry-checkout", issue: .init(key: "KEL-142", summary: "Retry failed checkout payments"))

        #expect(title.lead == "KEL-142")
        #expect(title.summary == "Retry failed checkout payments")
        #expect(title.branch == "kel-142-retry-checkout")
    }

    @Test func aWorkerWithoutAnIssueLeadsWithItsBranchOnce() {
        let title = WorkerTitle(branch: "fix-flaky-login-test", issue: nil)

        #expect(title.lead == "fix-flaky-login-test")
        #expect(title.summary == nil)
        #expect(title.branch == nil)
    }

    @Test func aBlankSummaryIsLeftOut() {
        #expect(WorkerTitle(branch: "b", issue: .init(key: "KEL-1", summary: "  ")).summary == nil)
    }

    @Test func itReadsAsOneLabel() {
        #expect(WorkerTitle(branch: "b", issue: .init(key: "KEL-1", summary: "Fix it")).spoken == "KEL-1, Fix it, b")
        #expect(WorkerTitle(branch: "b", issue: nil).spoken == "b")
    }
}
