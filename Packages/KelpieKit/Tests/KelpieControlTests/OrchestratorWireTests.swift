import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct OrchestratorWireTests {
    /// Scripts tell the orchestrator's terminals from the Scratchpad's by this list, because both have no project.
    @Test func stateReportsTheOrchestratorItsFolderSocketAndTerminals() throws {
        var snapshot = AppSnapshot(version: "1", windows: [])
        snapshot.orchestrator = OrchestratorSnapshot(isSelected: true, folder: "/o", socket: "/o.sock", terminals: [TerminalID(rawValue: 4)])

        let text = try #require(String(bytes: LineCodec.encode(snapshot), encoding: .utf8))

        #expect(text.contains(#""orchestrator":{"folder":"/o","isSelected":true,"socket":"/o.sock","terminals":[4]}"#))
    }
}
