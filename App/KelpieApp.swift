import KelpieUI
import SwiftUI

@main
struct KelpieApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings {
            Text("Kelpie has no settings yet.")
                .padding(40)
        }
        .commands { RegistryCommands(model: delegate.model) { delegate.window } }
    }
}
