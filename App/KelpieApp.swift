import KelpieUI
import SwiftUI

@main
struct KelpieApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // Kelpie's own settings window replaces this scene's menu item, so the scene stays empty.
        Settings { EmptyView() }
            .commands { RegistryCommands(model: delegate.model) { delegate.window } }
    }
}
