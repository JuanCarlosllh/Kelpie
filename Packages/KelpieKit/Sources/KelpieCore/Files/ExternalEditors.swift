public struct ExternalEditor: Equatable, Sendable, Identifiable {
    /// The bundle identifier, which LaunchServices resolves to the installed app.
    public let id: String
    public let name: String

    public init(_ id: String, _ name: String) {
        self.id = id
        self.name = name
    }
}

/// The editors Open With offers when installed. IDs follow GitHub Desktop's table in `app/src/lib/editors/darwin.ts`.
public enum ExternalEditors {
    public static let all = [
        ExternalEditor("com.google.android.studio", "Android Studio"),
        ExternalEditor("com.barebones.bbedit", "BBEdit"),
        ExternalEditor("com.jetbrains.CLion", "CLion"),
        ExternalEditor("com.todesktop.230313mzl4w4u92", "Cursor"),
        ExternalEditor("com.jetbrains.goland", "GoLand"),
        ExternalEditor("com.jetbrains.intellij", "IntelliJ IDEA"),
        ExternalEditor("com.jetbrains.intellij.ce", "IntelliJ IDEA CE"),
        ExternalEditor("com.panic.Nova", "Nova"),
        ExternalEditor("com.jetbrains.PhpStorm", "PhpStorm"),
        ExternalEditor("com.jetbrains.PyCharm", "PyCharm"),
        ExternalEditor("com.jetbrains.pycharm.ce", "PyCharm CE"),
        ExternalEditor("com.jetbrains.rider", "Rider"),
        ExternalEditor("com.jetbrains.RubyMine", "RubyMine"),
        ExternalEditor("com.jetbrains.RustRover", "RustRover"),
        ExternalEditor("com.sublimetext.4", "Sublime Text"),
        ExternalEditor("com.macromates.TextMate", "TextMate"),
        ExternalEditor("com.microsoft.VSCode", "Visual Studio Code"),
        ExternalEditor("com.microsoft.VSCodeInsiders", "Visual Studio Code - Insiders"),
        ExternalEditor("com.vscodium", "VSCodium"),
        ExternalEditor("com.jetbrains.WebStorm", "WebStorm"),
        ExternalEditor("com.exafunction.windsurf", "Windsurf"),
        ExternalEditor("com.apple.dt.Xcode", "Xcode"),
        ExternalEditor("dev.zed.Zed", "Zed"),
        ExternalEditor("dev.zed.Zed-Preview", "Zed Preview"),
    ]

    public static func editor(id: String) -> ExternalEditor? {
        all.first { $0.id == id }
    }
}
