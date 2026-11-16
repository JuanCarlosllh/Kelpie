import KelpieCore
import SwiftUI

/// Always above the rows, as Notes and Reminders place the search of their sidebars.
struct SidebarSearchField: View {
    let model: WorkspaceModel

    var body: some View {
        if model.isSidebarSearchShown {
            FilterField(
                placeholder: "Search",
                text: model.sidebarSearch.query,
                onChange: model.typeSidebarSearch,
                onDown: model.enterSidebarSearchResults,
                onLeave: model.leaveSidebarSearch,
                focusRequest: model.sidebarSearchFocusRequest,
            )
            .padding(.bottom, 8)
        }
    }
}

/// Says why the list is empty: a search without matches, or Agent Activity without agents.
struct SidebarEmptyNote: View {
    let model: WorkspaceModel

    var body: some View {
        if let text {
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.top, 6)
        }
    }

    private var text: String? {
        if let search = model.activeSidebarSearch { return "No Results for “\(search.query)”" }
        return model.projectOrder == .activity ? "No agents in projects" : nil
    }
}
