import KelpieCore

extension AppCommands {
    static func registerOpenInBrowser(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.openFileInBrowser) { arguments in
            try window.openInBrowser(FilesOpenInBrowserRequest(arguments: arguments, root: window.filesRoot()))
        }
    }
}
