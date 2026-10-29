import KelpieCore
import Testing

struct PaneArgumentsTests {
    private func rejects(_ message: String, _ parse: () throws -> Void) {
        #expect(throws: CommandError.invalidArguments(message)) { try parse() }
    }

    @Test func aSplitTakesItsOwnArgumentsAndLeavesTheLaunchArgumentsForTheTerminal() throws {
        let request = try SplitRequest(arguments: ["direction": "left", "pane": "2", "command": "make", "cwd": "/tmp", "env.A": "1"])

        #expect(request == SplitRequest(pane: PaneID(rawValue: 2), side: .left, content: .launch(["command": "make", "cwd": "/tmp", "env.A": "1"])))
    }

    @Test func aSplitMovesAnExistingTerminalOnlyWithoutLaunchArguments() throws {
        let request = try SplitRequest(arguments: ["direction": "down", "terminal": "3"])

        #expect(request.content == .existing(TerminalID(rawValue: 3)))
        rejects("terminal cannot be combined with launch arguments") {
            _ = try SplitRequest(arguments: ["direction": "down", "terminal": "3", "command": "ls"])
        }
    }

    @Test(arguments: ["", "north", "Right"])
    func aDirectionMustBeASide(value: String) {
        rejects("direction must be left, right, up or down") { _ = try SplitRequest(arguments: ["direction": value]) }
    }

    @Test func aDirectionIsRequired() {
        rejects("direction is required") { _ = try SplitRequest(arguments: [:]) }
    }

    @Test(arguments: ["pane", "terminal"], ["0", "-1", "x", ""])
    func idsArePositiveNumbers(key: String, value: String) {
        var arguments = ["terminal": "1", "pane": "1"]
        arguments[key] = value

        rejects("\(key) must be a \(key) ID from kelpie state") { _ = try MoveRequest(arguments: arguments) }
    }

    @Test func aMoveNeedsATerminalAndAPaneAndTakesAnIndexFromZero() throws {
        #expect(try MoveRequest(arguments: ["terminal": "4", "pane": "2", "index": "0"])
            == MoveRequest(terminal: TerminalID(rawValue: 4), pane: PaneID(rawValue: 2), index: 0))
        #expect(try MoveRequest(arguments: ["terminal": "4", "pane": "2"]).index == nil)
        rejects("terminal is required") { _ = try MoveRequest(arguments: ["pane": "2"]) }
        rejects("pane is required") { _ = try MoveRequest(arguments: ["terminal": "4"]) }
        rejects("index must be 0 or more") { _ = try MoveRequest(arguments: ["terminal": "4", "pane": "2", "index": "-1"]) }
        rejects("unknown argument side") { _ = try MoveRequest(arguments: ["terminal": "4", "pane": "2", "side": "left"]) }
    }

    @Test func aResizeMovesTenPointsByDefault() throws {
        #expect(try ResizeRequest(arguments: ["direction": "up"]) == ResizeRequest(pane: nil, side: .up, change: .points(10)))
        #expect(try ResizeRequest(arguments: ["direction": "up", "amount": "2000"]).change == .points(2000))
        #expect(try ResizeRequest(arguments: ["direction": "up", "ratio": "0.1"]).change == .ratio(0.1))
    }

    @Test(arguments: ["0", "2001", "x", "1.5"])
    func anAmountIsWholePointsUpTo2000(value: String) {
        rejects("amount must be 1 to 2000 points") { _ = try ResizeRequest(arguments: ["direction": "up", "amount": value]) }
    }

    @Test(arguments: ["0.05", "0.95", "nan", "x"])
    func aRatioStaysBetweenATenthAndNineTenths(value: String) {
        rejects("ratio must be 0.1 to 0.9") { _ = try ResizeRequest(arguments: ["direction": "up", "ratio": value]) }
    }

    @Test func aResizeTakesAnAmountOrARatioNotBoth() {
        rejects("pass amount or ratio, not both") {
            _ = try ResizeRequest(arguments: ["direction": "up", "amount": "5", "ratio": "0.5"])
        }
    }

    @Test(arguments: [
        ("left", FocusTarget.side(.left)), ("right", .side(.right)), ("up", .side(.up)), ("down", .side(.down)),
        ("previous", .previous), ("next", .next),
    ])
    func focusTakesASideOrAnOrder(value: String, target: FocusTarget) throws {
        #expect(try FocusTarget(arguments: ["direction": value]) == target)
    }

    @Test func focusRejectsOtherWords() {
        rejects("direction must be left, right, up, down, previous or next") { _ = try FocusTarget(arguments: ["direction": "back"]) }
    }

    @Test func aTerminalIsSelectedByIDOrByItsNeighbour() throws {
        #expect(try TerminalSelection(arguments: ["terminal": "3"]) == .terminal(TerminalID(rawValue: 3)))
        #expect(try TerminalSelection(arguments: ["direction": "previous"]) == .offset(-1))
        #expect(try TerminalSelection(arguments: ["direction": "next"]) == .offset(1))
        rejects("pass terminal or direction, not both") { _ = try TerminalSelection(arguments: ["terminal": "3", "direction": "next"]) }
        rejects("terminal or direction is required") { _ = try TerminalSelection(arguments: [:]) }
        rejects("direction must be previous or next") { _ = try TerminalSelection(arguments: ["direction": "left"]) }
    }

    @Test func aNewTerminalTakesAPaneAndLeavesTheRestForTheLaunch() throws {
        let request = try NewTerminalRequest(arguments: ["pane": "5", "command": "ls"])

        #expect(request == NewTerminalRequest(pane: PaneID(rawValue: 5), launchArguments: ["command": "ls"]))
    }

    @Test func aZoomTakesAnOptionalPane() throws {
        #expect(try PaneID.target(in: [:]) == nil)
        #expect(try PaneID.target(in: ["pane": "2"]) == PaneID(rawValue: 2))
        rejects("unknown argument terminal") { _ = try PaneID.target(in: ["terminal": "2"]) }
    }
}
