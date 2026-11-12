import KelpieCore
@testable import KelpieUI
import Testing

/// The placement is one setting, so the dashboard's menu changes the setting and Settings shows the same choice.
@MainActor
struct WorkerPlacementMenuTests {
    @Test(arguments: WorkerPlacement.allCases)
    func choosingAPlacementSetsTheSetting(placement: WorkerPlacement) {
        let model = WorkspaceModel()
        var ran: [(CommandDescriptor, [String: String])] = []
        model.commands = { ran.append(($0, $1)) }

        model.placeWorkers(placement)

        #expect(ran.map(\.0) == [.setSetting])
        #expect(ran.map(\.1) == [["key": "orchestrator.worker-placement", "value": placement.rawValue]])
    }
}
