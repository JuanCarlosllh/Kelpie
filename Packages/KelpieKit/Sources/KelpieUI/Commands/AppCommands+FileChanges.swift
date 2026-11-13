import Foundation
import KelpieCore

extension AppCommands {
    static func registerFileChanges(in registry: CommandRegistry, window: MainWindow) {
        registerOpenInBrowser(in: registry, window: window)
        registry.register(answering: .duplicateFile) { arguments in
            try await .path(window.duplicateFile(FilesDuplicateRequest(arguments: arguments, root: window.filesRoot())))
        }
        registry.register(answering: .renameFile) { arguments in
            try await .path(window.renameFile(FilesRenameRequest(arguments: arguments, root: window.filesRoot())))
        }
        registry.register(answering: .newFile) { arguments in
            try await .path(window.newEntry(FilesNewRequest(arguments: arguments, root: window.filesRoot()), isFolder: false))
        }
        registry.register(answering: .newFolder) { arguments in
            try await .path(window.newEntry(FilesNewRequest(arguments: arguments, root: window.filesRoot()), isFolder: true))
        }
        registry.register(.trashFile) { arguments in
            try await window.trashFile(FilesTrashRequest(arguments: arguments, root: window.filesRoot()))
        }
    }
}
