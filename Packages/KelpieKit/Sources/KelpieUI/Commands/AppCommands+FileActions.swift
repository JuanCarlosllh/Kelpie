import Foundation
import KelpieCore

extension AppCommands {
    static func registerFileActions(in registry: CommandRegistry, window: MainWindow) {
        registry.register(.copyFile) { arguments in
            try window.copyFile(FilesCopyRequest(arguments: arguments, root: window.filesRoot()))
        }
        registry.register(.copyFilePath) { arguments in
            try window.copyFilePath(FilesCopyPathRequest(arguments: arguments, root: window.filesRoot()))
        }
        registry.register(.openFileInBrowser) { arguments in
            try window.openInBrowser(FilesOpenInBrowserRequest(arguments: arguments, root: window.filesRoot()))
        }
        registry.register(answering: .duplicateFile) { arguments in
            let request = try FilesDuplicateRequest(arguments: arguments, root: window.filesRoot())
            return try await request.answer(window.duplicateFiles(request))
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
        registry.register(answering: .moveFiles) { arguments in
            try await .paths(window.moveFiles(FilesMoveRequest(arguments: arguments, root: window.filesRoot())))
        }
        registry.register(.trashFile) { arguments in
            try await window.trashFiles(FilesTrashRequest(arguments: arguments, root: window.filesRoot()))
        }
    }
}
