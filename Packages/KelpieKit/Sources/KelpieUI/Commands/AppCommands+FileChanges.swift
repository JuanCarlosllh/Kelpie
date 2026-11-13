import Foundation
import KelpieCore

extension AppCommands {
    static func registerFileChanges(in registry: CommandRegistry, window: MainWindow) {
        registry.register(answering: .duplicateFile) { arguments in
            try await .path(window.duplicateFile(FilesDuplicateRequest(arguments: arguments, root: window.filesRoot())))
        }
        registry.register(answering: .renameFile) { arguments in
            try await .path(window.renameFile(FilesRenameRequest(arguments: arguments, root: window.filesRoot())))
        }
    }
}
