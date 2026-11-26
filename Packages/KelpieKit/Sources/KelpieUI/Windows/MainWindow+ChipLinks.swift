import AppKit
import KelpieCore

extension MainWindow {
    /// A conversation list's links near the screen replace those it showed before, and a link never asked about is asked about now.
    func mentionLinks(_ links: ConversationLinks, from list: ObjectIdentifier) {
        if jiraTasks.mention(links.jira, from: list) { Task { await refreshJiraIssues() } }
        if pullRequestTasks.links.mention(links.gitHub, from: list) { Task { await refreshLinkedItems() } }
    }

    /// Asks only while the user can see the window, as the pull requests of the sidebar are.
    func refreshLinkedItems() async {
        guard NSApp.isActive, window.isVisible else { return }
        await pullRequestTasks.links.refresh()
    }
}
