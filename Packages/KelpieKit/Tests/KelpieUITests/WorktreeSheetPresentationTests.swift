import AppKit
import KelpieCore
@testable import KelpieUI
import SwiftUI
import Testing

@MainActor
struct WorktreeSheetPresentationTests {
    private let project = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")

    // Catches: the sheet and its SwiftUI content resizing each other while it opens, which AppKit ends with an exception
    @Test(arguments: [true, false])
    func theSheetOpensAndSettlesOnItsWindow(hasTracker: Bool) async throws {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        let branches = [ListedBranch(name: "main", location: .both, committed: .now)]
        let sheet = MainWindow.worktreeSheetWindow(
            projects: [project],
            actions: WorktreeSheetActions(
                lookUp: { _ in .failure(.unknown("worktree.create")) },
                create: { _ in .created(note: nil) },
                close: { _ in },
                branches: { _ in (branches, "origin/main") },
            ),
            form: WorktreeForm(project: project.id, hasTracker: hasTracker),
        )

        window.beginSheet(sheet, completionHandler: nil)
        for _ in 0 ..< 20 {
            try await Task.sleep(for: .milliseconds(50))
        }

        #expect(window.attachedSheet === sheet)
        #expect(sheet.frame.height > 100)
        let settled = sheet.frame
        try await Task.sleep(for: .milliseconds(200))
        #expect(sheet.frame == settled)
        window.endSheet(sheet)
    }
}
