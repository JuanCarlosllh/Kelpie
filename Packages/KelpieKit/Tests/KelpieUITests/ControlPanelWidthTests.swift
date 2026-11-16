import AppKit
import KelpieCore
@testable import KelpieUI
import SwiftUI
import Testing

/// SwiftUI sizes the board inside an AppKit scroll view, so these run against a real window.
@MainActor
final class ControlPanelWidthTests {
    private let model = WorkspaceModel()
    private var windows: [NSWindow] = []

    private func card(_ id: Int, project: Int, state: AgentState) -> BoardCard {
        BoardCard(
            terminal: TerminalID(rawValue: id), space: .project(ProjectID(rawValue: project)), project: ProjectID(rawValue: project),
            projectName: "project-\(project)", title: "agent \(id)", branch: "feature-\(id)", state: state, since: Date(timeIntervalSince1970: 1000),
            detail: AgentDetail(prompt: "a prompt long enough to wrap over more than one line of a card in its column"),
        )
    }

    private func overflow(_ lanes: BoardLanes, width: Double) throws -> Double {
        model.controlPanel = ControlPanelBoard(
            isShown: true, lanes: lanes,
            cards: (1 ... 12).map { card($0, project: $0 % 3, state: AgentState.allCases[$0 % 4]) },
        )
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 700), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: ControlPanelView(model: model))
        windows.append(window)
        let content = try #require(window.contentView)
        content.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.1)
        content.layoutSubtreeIfNeeded()
        let scroll = try #require(Self.scrollViews(in: content).max { $0.frame.width < $1.frame.width })
        let document = try #require(scroll.documentView)
        return Double(document.frame.width - scroll.contentView.bounds.width)
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews(in:))
    }

    /// A vertical scroll bar takes room once the lanes outgrow the window, and the board must give it up instead of scrolling sideways.
    @Test(arguments: [BoardLanes.none, .project])
    func aWideBoardFillsTheWindowWithoutScrollingSideways(lanes: BoardLanes) throws {
        let overflow = try overflow(lanes, width: 1400)
        #expect(abs(overflow) <= 0.5, "the board is \(overflow) points wider than its scroll view")
    }

    @Test(arguments: [BoardLanes.none, .project])
    func aNarrowWindowScrollsTheBoardSidewaysToReachEveryColumn(lanes: BoardLanes) throws {
        #expect(try overflow(lanes, width: 700) > 200)
    }
}
