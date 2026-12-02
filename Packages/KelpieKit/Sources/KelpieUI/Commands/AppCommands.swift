import AppKit
import KelpieCore

@MainActor
public enum AppCommands {
    public static func register(in registry: CommandRegistry, window: MainWindow, settings: SettingsWindow) {
        registry.register(.closeWindow) { arguments in
            try arguments.rejectUnknown(allowing: "window")
            guard let value = arguments["window"] else { return try window.close(window: nil) }
            guard let number = Int(value) else { throw CommandError.invalidArguments("window must be a window number from kelpie state") }
            try window.close(window: number)
        }
        registerTerminals(in: registry, window: window)
        registerConversations(in: registry, window: window)
        registerFiles(in: registry, window: window)
        registerDiffs(in: registry, window: window)
        registerPanes(in: registry, window: window)
        registerProjects(in: registry, window: window)
        registerInspector(in: registry, window: window)
        registerBrowser(in: registry, window: window)
        registerExtensions(in: registry, window: window)
        registerClaudeUsage(in: registry, window: window)
        registerUpdates(in: registry, window: window)
        registerControlPanel(in: registry, window: window)
        registerOrchestrator(in: registry, window: window, settings: settings)
        registerSettings(in: registry, settings: settings)
        registry.register(.quit) { _ in
            // Deferred so the control reply for app.quit is written before the quit drain starts.
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    private static func registerTerminals(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.newTerminal) { arguments in
            let request = try NewTerminalRequest(arguments: arguments)
            let launch = try TerminalLaunch(arguments: request.launchArguments, home: NSHomeDirectory(), folder: window.startFolder(for: request.pane))
            if let pane = request.pane {
                _ = try await window.open(launch, in: pane)
            } else {
                _ = try await window.open(launch)
            }
        }
        registry.register(.closeTerminal) { arguments in
            var rest = arguments
            let force = try rest.takeFlag("force")
            try window.close(TerminalID.target(in: rest), force: force)
        }
        registry.register(.closeOtherTerminals) { arguments in
            var rest = arguments
            let force = try rest.takeFlag("force")
            try window.closeOthers(TerminalID.target(in: rest), force: force)
        }
        registry.register(.selectTerminal) { arguments in
            switch try TerminalSelection(arguments: arguments) {
            case let .terminal(id): try window.select(terminal: id)
            case let .offset(offset): window.selectTab(offset: offset)
            }
        }
        registry.register(.goBack) { arguments in
            try arguments.rejectUnknown()
            try window.goBack()
        }
        registry.register(.goForward) { arguments in
            try arguments.rejectUnknown()
            try window.goForward()
        }
    }

    private static func registerDiffs(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.openDiff) { arguments in
            try window.openDiff(DiffOpenRequest(arguments: arguments, home: NSHomeDirectory()))
        }
        registry.register(.keepDiff) { arguments in
            try window.keepDiff(TerminalID.target(in: arguments))
        }
        registry.register(.nextDiff) { arguments in
            try window.stepDiff(TerminalID.target(in: arguments), by: 1)
        }
        registry.register(.previousDiff) { arguments in
            try window.stepDiff(TerminalID.target(in: arguments), by: -1)
        }
    }

    private static func registerFiles(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.openFile) { arguments in
            try window.openFile(FileOpenRequest(arguments: arguments, home: NSHomeDirectory()))
        }
        registry.register(.saveFile) { arguments in
            try window.saveFile(TerminalID.target(in: arguments))
        }
        registry.register(.openMarkdown) { arguments in
            try window.openMarkdown(MarkdownOpenRequest(arguments: arguments, home: NSHomeDirectory()))
        }
        registry.register(.followMarkdownLink) { arguments in
            try window.followMarkdownLink(MarkdownFollowRequest(arguments: arguments))
        }
        registry.register(.filterFiles) { arguments in
            try window.filterFiles(FilesFilterRequest(arguments: arguments).query)
        }
        registry.register(.refreshFiles) { arguments in
            try arguments.rejectUnknown()
            try window.refreshFiles()
        }
        registry.register(.showFilesInFinder) { arguments in
            try window.showFilesInFinder(FilesShowInFinderRequest(arguments: arguments, root: window.filesRoot()))
        }
        registry.register(.openFilesWith) { arguments in
            try await window.openFiles(with: FilesOpenWithRequest(arguments: arguments, root: window.filesRoot()))
        }
        registerFileActions(in: registry, window: window)
    }

    private static func registerPanes(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.splitPane) { arguments in
            let request = try SplitRequest(arguments: arguments)
            switch request.content {
            case let .existing(terminal):
                try window.split(request.pane, side: request.side, moving: terminal)
            case let .launch(launchArguments):
                let launch = try TerminalLaunch(arguments: launchArguments, home: NSHomeDirectory(), folder: window.startFolder(for: request.pane))
                try await window.split(request.pane, side: request.side, launching: launch)
            }
        }
        registry.register(.moveTerminal) { arguments in
            try window.move(MoveRequest(arguments: arguments))
        }
        registry.register(.focusPane) { arguments in
            try window.focus(FocusTarget(arguments: arguments))
        }
        registry.register(.resizePane) { arguments in
            try window.resize(ResizeRequest(arguments: arguments))
        }
        registry.register(.equalizePanes) { arguments in
            try arguments.rejectUnknown()
            window.equalize()
        }
        registry.register(.zoomPane) { arguments in
            try window.toggleZoom(PaneID.target(in: arguments))
        }
        registry.register(.toggleSidebar) { arguments in
            try arguments.rejectUnknown()
            window.toggleSidebar()
        }
        registry.register(.focusSidebar) { arguments in
            try arguments.rejectUnknown()
            window.focusSidebar()
        }
        registry.register(.sortSidebar) { arguments in
            try window.sortProjects(ProjectOrder.target(in: arguments))
        }
        registry.register(.groupSidebar) { arguments in
            try window.groupProjects(SidebarGrouping.target(in: arguments))
        }
        registry.register(.searchSidebar) { arguments in
            try window.searchSidebar(SidebarSearchRequest(arguments: arguments))
        }
    }

    private static func registerProjects(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.addProject) { arguments in
            try await window.addProject(folder: Folder.target(in: arguments, home: NSHomeDirectory()))
        }
        registry.register(.removeProject) { arguments in
            var rest = arguments
            let force = try rest.takeFlag("force")
            try window.removeProject(ProjectID.target(in: rest), force: force)
        }
        registry.register(.moveProject) { arguments in
            try window.moveProject(ProjectMoveRequest(arguments: arguments))
        }
        registry.register(.setProjectColor) { arguments in
            try window.setProjectColor(ProjectColorRequest(arguments: arguments))
        }
        registry.register(.selectSpace) { arguments in
            try await window.open(Space.target(in: arguments))
        }
        registry.register(answering: .createWorktree) { arguments in
            try await .createdWorktree(window.createWorktree(WorktreeRequest(arguments: arguments)))
        }
        registry.register(.deleteWorktree) { arguments in
            try await window.deleteWorktree(WorktreeDeletionRequest(arguments: arguments))
        }
        registry.register(.unlinkCompanion) { arguments in
            try window.unlinkCompanion(CompanionUnlinkRequest(arguments: arguments))
        }
        registry.register(.openPullRequest) { arguments in
            let target = try PullRequestItem.target(in: arguments)
            try window.openPullRequest(of: target.space, number: target.number, item: target.item)
        }
        registry.register(.previewPullRequest) { arguments in
            try window.togglePullRequestCard(of: arguments.isEmpty ? nil : Space.target(in: arguments))
        }
        registry.register(.openJiraIssue) { arguments in
            try window.openJiraIssue(of: arguments.isEmpty ? nil : Space.target(in: arguments))
        }
        registry.register(.openIssue) { arguments in
            let target = try IssueItem.target(in: arguments)
            try window.openIssue(of: target.space, item: target.item)
        }
    }

    private static func registerInspector(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.toggleInspector) { arguments in
            try arguments.rejectUnknown()
            window.toggleInspector()
        }
        registry.register(.selectInspectorSection) { arguments in
            try window.showInspector(InspectorSection.target(in: arguments))
        }
    }

    static func registerSettings(in registry: CommandRegistry, settings: SettingsWindow) {
        registry.register(.openSettings) { arguments in
            try arguments.rejectUnknown(allowing: "key", "section")
            if let key = arguments["key"] {
                try settings.model.open(at: SettingKey(rawValue: key))
            } else if let name = arguments["section"] {
                guard let section = SettingSection(rawValue: name) else {
                    throw CommandError.invalidArguments("section must be one of \(SettingSection.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                settings.model.open(section)
            }
            settings.show()
        }
        registry.register(.setSetting) { arguments in
            try arguments.rejectUnknown(allowing: "key", "value")
            guard let key = arguments["key"] else { throw CommandError.invalidArguments("key is required") }
            guard let value = arguments["value"] else { throw CommandError.invalidArguments("value is required") }
            try settings.model.set(SettingKey(rawValue: key), to: value)
        }
        registry.register(.resetSetting) { arguments in
            try arguments.rejectUnknown(allowing: "key")
            guard let key = arguments["key"] else { throw CommandError.invalidArguments("key is required") }
            try settings.model.reset(SettingKey(rawValue: key))
        }
        registry.register(.addTheme) { arguments in
            try arguments.rejectUnknown(allowing: "url")
            guard let url = arguments["url"] else { throw CommandError.invalidArguments("url is required") }
            try await settings.model.addTheme(url)
        }
        registry.register(.removeTheme) { arguments in
            try arguments.rejectUnknown(allowing: "extension")
            guard let id = arguments["extension"] else { throw CommandError.invalidArguments("extension is required") }
            try settings.model.removeTheme(id)
        }
    }
}

extension AppCommands {
    private static func registerBrowser(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.openBrowser) { arguments in
            try window.openBrowser(BrowserOpenRequest(arguments: arguments))
        }
        registry.register(.loadBrowser) { arguments in
            let request = try BrowserLoadRequest(arguments: arguments)
            try window.browser(request.tab).load(request.url)
        }
        let actions: [(CommandDescriptor, (BrowserContent) -> Void)] = [
            (.browserBack, { $0.back() }), (.browserForward, { $0.forward() }), (.reloadBrowser, { $0.reload() }),
            (.stopBrowser, { $0.stop() }), (.focusBrowserURL, { $0.focusURL() }),
            (.zoomInBrowser, { $0.zoom(by: 1) }), (.zoomOutBrowser, { $0.zoom(by: -1) }), (.actualSizeBrowser, { $0.zoom(by: 0) }),
            (.printBrowser, { $0.printPage() }),
        ]
        for (descriptor, action) in actions {
            registry.register(descriptor) { arguments in try action(window.browser(TerminalID.target(in: arguments))) }
        }
        registry.register(.clearBrowserData) { arguments in
            try await window.browser(TerminalID.target(in: arguments)).clearData()
        }
        registry.register(.inspectBrowser) { arguments in
            try await window.browser(TerminalID.target(in: arguments)).toggleInspector()
        }
    }

    private static func registerExtensions(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.installExtension) { arguments in
            try await window.extensionHost().install(ExtensionInstallRequest(arguments: arguments))
        }
        registry.register(.enableExtension) { arguments in
            let request = try ExtensionTargetRequest(arguments: arguments, takesEnabled: true)
            try await window.extensionHost().setEnabled(request.id, request.enabled)
        }
        registry.register(.removeExtension) { arguments in
            try await window.extensionHost().remove(ExtensionTargetRequest(arguments: arguments).id)
        }
        registry.register(.updateExtensions) { arguments in
            try await window.extensionHost().update(ExtensionUpdateRequest(arguments: arguments))
        }
        registry.register(.extensionAction) { arguments in
            try window.runExtensionAction(ExtensionActionRequest(arguments: arguments))
        }
        registry.register(.openExtensionOptions) { arguments in
            try window.openExtensionOptions(ExtensionOptionsRequest(arguments: arguments))
        }
    }
}
