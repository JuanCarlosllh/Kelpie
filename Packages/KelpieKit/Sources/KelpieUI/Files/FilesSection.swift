import KelpieCore
import SwiftUI

struct FilesSection: View {
    let model: WorkspaceModel

    var body: some View {
        if model.files.root == nil {
            ContentUnavailableView("No Folder", systemImage: "folder", description: Text("The Scratchpad has no folder. Select a project to see its files."))
        } else {
            FileOutline(model: model, tree: model.files)
        }
    }
}
