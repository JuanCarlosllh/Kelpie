import AppKit
import KelpieCore
@testable import KelpieUI
import SwiftUI
import Testing

@MainActor
struct WindowChromeTests {
    @Test func theContentRunsUnderTheTitleBarSoTheSidebarReachesTheTop() throws {
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        window.setContentSize(NSSize(width: 800, height: 500))

        #expect(try #require(window.contentView).frame.height == window.frame.height)
    }

    /// Without a toolbar AppKit puts the buttons 9 pt from the corner, on the edge of the floating sidebar.
    @Test func theWindowButtonsSitInsideTheSidebarLikeFinder() throws {
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        window.setContentSize(NSSize(width: 800, height: 500))
        let close = try #require(window.standardWindowButton(.closeButton))

        let frame = close.convert(close.bounds, to: nil)

        #expect(frame.minX >= 16)
        #expect(window.frame.height - frame.maxY >= 16)
    }

    /// A toolbar that shows labels is 14 pt taller, which pushes the tabs and the sidebar rows down.
    @Test func theTitleBarIsCentredOnTheWindowButtons() throws {
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        window.setContentSize(NSSize(width: 800, height: 500))
        let close = try #require(window.standardWindowButton(.closeButton))

        let centre = window.frame.height - close.convert(close.bounds, to: nil).midY

        #expect(abs(window.frame.height - window.contentLayoutRect.maxY - 2 * centre) < 0.5)
    }

    @Test func theTitleShowsInTheTitleBarBesideTheSidebar() {
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: WindowToolbar())

        #expect(window.titleVisibility == .visible)
    }

    /// A taller title bar would push the tabs and the sidebar rows down whenever the space has a branch.
    @Test func theBranchLineKeepsTheTitleBarHeight() throws {
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: WindowToolbar())
        window.setContentSize(NSSize(width: 800, height: 500))
        let titleBar = { window.frame.height - window.contentLayoutRect.maxY }
        let oneLine = titleBar()

        window.subtitle = "ACME-1/try-it"
        try #require(window.contentView?.superview).layoutSubtreeIfNeeded()

        #expect(titleBar() == oneLine)
    }

    /// Items before the tracking separator sit above the sidebar and stay beside the window buttons when it hides.
    @Test func theSidebarToggleSitsInTheTitleBarAboveTheSidebar() throws {
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)

        #expect(try #require(window.toolbar).items.map(\.itemIdentifier) == [
            WindowToolbar.sidebarToggle, .sidebarTrackingSeparator, WindowToolbar.history,
            .flexibleSpace, WindowToolbar.update, WindowToolbar.waiting, WindowToolbar.claudeUsage,
            .space, WindowToolbar.branchReview, .inspectorTrackingSeparator, .flexibleSpace, WindowToolbar.inspectorSections,
        ])
    }

    /// Without the tracking separator the sections stay over the terminals when the inspector opens.
    @Test func theInspectorSectionsSitAboveTheInspector() throws {
        let model = WorkspaceModel()
        let window = WindowChrome.window(hosting: MainView(model: model, stack: TerminalStack(model: model)), toolbar: WindowToolbar())
        window.setContentSize(NSSize(width: 1100, height: 720))
        try #require(window.contentView).layoutSubtreeIfNeeded()
        let items = try #require(window.toolbar).items
        let separator = try #require(items.first { $0.itemIdentifier == .inspectorTrackingSeparator } as? NSTrackingSeparatorToolbarItem)

        #expect((separator.splitView.delegate as? NSSplitViewController)?.splitViewItems.last?.behavior == .inspector)
    }

    @Test func theSectionButtonsFollowTheSectionOrder() throws {
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        let group = try #require(window.toolbar?.items.first { $0.itemIdentifier == WindowToolbar.inspectorSections } as? NSToolbarItemGroup)

        #expect(group === toolbar.sections)
        #expect(group.subitems.map(\.label) == InspectorSection.allCases.map(\.title))
    }

    /// An automatic group folds into a pull-down when its space runs short, which hid the four icons behind a chevron.
    @Test func theSectionButtonsNeverFoldIntoAMenu() throws {
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        let group = try #require(window.toolbar?.items.first { $0.itemIdentifier == WindowToolbar.inspectorSections } as? NSToolbarItemGroup)

        #expect(group.controlRepresentation == .expanded)
        #expect(group.visibilityPriority == .high)
    }

    /// With the inspector hidden, a second item there folded the sections into a menu or made AppKit lay out the toolbar on every frame.
    @Test func onlyTheSectionsSitAfterTheInspectorSeparator() throws {
        let identifiers = WindowToolbar().toolbarDefaultItemIdentifiers(NSToolbar())
        let separator = try #require(identifiers.firstIndex(of: .inspectorTrackingSeparator))

        #expect(identifiers[(separator + 1)...].filter { $0 != .flexibleSpace } == [WindowToolbar.inspectorSections])
    }

    /// As in Keynote, a section button opens its section, and the shown section's button closes the inspector.
    @Test func aSectionButtonOpensItsSectionOrClosesTheShownOne() throws {
        var toggles = 0
        var selected: [InspectorSection] = []
        let toolbar = WindowToolbar()
        toolbar.toggleInspector = { toggles += 1 }
        toolbar.selectInspectorSection = { selected.append($0) }
        _ = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        let click = { (section: InspectorSection) in
            let index = try #require(InspectorSection.allCases.firstIndex(of: section))
            toolbar.sections.setSelected(!toolbar.sections.isSelected(at: index), at: index)
            try NSApp.sendAction(#require(toolbar.sections.action), to: toolbar.sections.target, from: toolbar.sections)
        }

        try click(.sourceControl)
        toolbar.showInspector(.files)
        try click(.pullRequest)
        toolbar.showInspector(.pullRequest)
        try click(.pullRequest)

        #expect(selected == [.sourceControl, .pullRequest])
        #expect(toggles == 1)
    }

    @Test func onlyTheShownSectionIsHighlighted() {
        let toolbar = WindowToolbar()
        _ = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        let highlighted = { InspectorSection.allCases.indices.filter { toolbar.sections.isSelected(at: $0) } }

        #expect(highlighted().isEmpty)
        toolbar.showInspector(.pullRequest)
        #expect(highlighted() == [2])
        toolbar.showInspector(nil)
        #expect(highlighted().isEmpty)
    }

    /// AppKit places navigational items before the title, as Finder does with its back and forward buttons.
    @Test func backAndForwardSitBeforeTheTitleInOneGroup() throws {
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        let group = try #require(window.toolbar?.items.first { $0.itemIdentifier == WindowToolbar.history } as? NSToolbarItemGroup)

        #expect(group.itemIdentifier == WindowToolbar.history)
        #expect(group.isNavigational)
        #expect(group.subitems == [toolbar.back, toolbar.forward])
    }

    /// AppKit validates visible items on its own, and an item whose target takes its action would turn on.
    @Test func theArrowsFollowTheHistoryWheneverAppKitValidatesThem() {
        let toolbar = WindowToolbar()
        _ = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)

        toolbar.showHistory(canGoBack: true, canGoForward: false)
        toolbar.back.validate()
        toolbar.forward.validate()

        #expect(toolbar.back.isEnabled)
        #expect(!toolbar.forward.isEnabled)
    }

    @Test func eachArrowTakesItsStep() throws {
        var steps: [HistoryStep] = []
        let toolbar = WindowToolbar()
        toolbar.takeStep = { steps.append($0) }
        _ = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)

        for item in [toolbar.back, toolbar.forward] {
            try NSApp.sendAction(#require(item.action), to: item.target, from: item)
        }

        #expect(steps == [.back, .forward])
    }

    /// Like a section button, Review Branch looks pressed while its review shows, and a click then closes it.
    @Test func theBranchReviewButtonStandsOutWhileTheReviewShows() {
        let toolbar = WindowToolbar()
        let item = toolbar.branchReviewButton

        toolbar.showBranchReview(isEnabled: true, isShown: true)
        #expect(item.style == .prominent)

        toolbar.showBranchReview(isEnabled: true, isShown: false)
        #expect(item.style == .plain)
    }

    /// The scratchpad and the orchestrator have no branch, and AppKit would turn on any item whose target takes its action.
    @Test func theBranchReviewButtonIsDimmedWithoutABranchAndOpensTheReviewWithOne() throws {
        var reviews = 0
        let toolbar = WindowToolbar()
        toolbar.reviewBranch = { reviews += 1 }
        _ = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        let item = toolbar.branchReviewButton

        toolbar.showBranchReview(isEnabled: false, isShown: false)
        item.validate()
        #expect(!item.isEnabled)

        toolbar.showBranchReview(isEnabled: true, isShown: false)
        item.validate()
        try NSApp.sendAction(#require(item.action), to: item.target, from: item)

        #expect(item.isEnabled)
        #expect(reviews == 1)
    }

    @Test func theSidebarToggleRunsTheToggleAction() throws {
        var toggles = 0
        let toolbar = WindowToolbar()
        toolbar.toggleSidebar = { toggles += 1 }
        let window = WindowChrome.window(hosting: Titled(title: "Scratchpad"), toolbar: toolbar)
        let item = try #require(window.toolbar?.items.first)

        try NSApp.sendAction(#require(item.action), to: item.target, from: item)

        #expect(toggles == 1)
    }

    /// The title bar is kept free for window controls, so no tab may sit in it.
    @Test func theTabStripsStartBelowTheTitleBar() throws {
        let model = WorkspaceModel()
        let stack = TerminalStack(model: model)
        let toolbar = WindowToolbar()
        let window = WindowChrome.window(hosting: MainView(model: model, stack: stack), toolbar: toolbar)
        window.setContentSize(NSSize(width: 800, height: 500))
        try #require(window.contentView).layoutSubtreeIfNeeded()

        #expect(stack.convert(stack.bounds, to: nil).maxY <= window.contentLayoutRect.maxY)
    }

    private nonisolated static let content = CGRect(x: 0, y: 0, width: 600, height: 400)

    /// Without the margin the tabs touch the line under the title bar.
    @Test(arguments: [
        (CGRect(x: 0, y: 0, width: 300, height: 400), 36.0),
        (CGRect(x: 300, y: 0, width: 300, height: 400), 36.0),
        (CGRect(x: 0, y: 200, width: 300, height: 200), 31.5),
    ])
    func aTopRowStripLeavesATabMarginUnderTheTitleBarLineAndALowerOneSharesTheGap(pane: CGRect, height: Double) {
        #expect(pane.stripHeight(in: Self.content) == height)
    }

    /// The window server moves the window from any title bar area that no view reports as opaque, before a tab sees the drag.
    @Test func titleRowViewsThatTakeDragsKeepTheWindowServerFromMovingTheWindow() throws {
        let frame = CGRect(x: 0, y: 0, width: 300, height: 52)
        for view: NSView in [WindowDragView(frame: frame), DividerView(frame: frame)] {
            let opaque = try #require(view.value(forKey: "_opaqueRectForWindowMoveWhenInTitlebar") as? NSValue)

            #expect(opaque.rectValue == view.bounds, "\(type(of: view)) leaves the title row draggable")
        }
    }

    @Test(arguments: [
        (nil, TitleBarDoubleClick.zoom),
        ("Maximize", .zoom),
        ("Fill", .zoom),
        ("Minimize", .minimize),
        ("None", .ignore),
    ] as [(String?, TitleBarDoubleClick)])
    func aDoubleClickInTheTitleRowFollowsTheSystemSettingLikeANativeTitleBar(setting: String?, action: TitleBarDoubleClick) {
        #expect(TitleBarDoubleClick(setting: setting) == action)
    }
}

private struct Titled: View {
    let title: String

    var body: some View {
        NavigationSplitView {
            List { Text(title) }
        } detail: {
            Text(title).navigationTitle(title)
        }
    }
}
