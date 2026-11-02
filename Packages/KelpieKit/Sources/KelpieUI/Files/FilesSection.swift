import KelpieCore
import SwiftUI

struct FilesSection: View {
    let model: WorkspaceModel

    var body: some View {
        if model.files.root == nil {
            ContentUnavailableView("No Folder", systemImage: "folder", description: Text("The Scratchpad has no folder. Select a project to see its files."))
        } else {
            VStack(spacing: 0) {
                FilesHeader(model: model)
                Divider()
                list
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    @ViewBuilder private var list: some View {
        let filter = model.fileFilter
        if let results = filter.results {
            if results.rows(limit: 1).isEmpty {
                ContentUnavailableView.search(text: filter.query.trimmingCharacters(in: .whitespaces))
                    .frame(maxHeight: .infinity)
            } else {
                FileOutline(model: model, tree: results)
                if let note = Self.note(on: filter) {
                    Text(verbatim: note).font(.caption).foregroundStyle(.secondary).padding(8)
                }
            }
        } else if filter.isListing {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            FileOutline(model: model, tree: model.files)
        }
    }

    static func note(on filter: FileFilterState) -> String? {
        if filter.total > FileFilterTasks.matchLimit {
            return "Showing \(FileFilterTasks.matchLimit.formatted()) of \(filter.total.formatted()) files"
        }
        return filter.isComplete ? nil : "Not every file in this folder was searched"
    }
}
