import AppKit
import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import SwiftUI
import Testing

/// When a field commits lives in SwiftUI focus and tasks, so these type into the Jira section in a real window.
@MainActor
@Suite("Settings fields", .serialized)
struct SettingsFieldTests {
    private let file: SettingsFile
    private let secrets = KeptSecrets()
    private let model: SettingsModel
    private let settings: SettingsWindow
    private let window: NSWindow

    init() throws {
        _ = NSApplication.shared
        let folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        file = SettingsFile(url: folder.appendingPathComponent("Kelpie/settings.json"))
        let sinks = AttackSinks()
        model = SettingsModel(
            values: file.load(), store: file, terminal: sinks, files: sinks, reviews: sinks, editors: sinks, readers: sinks, icons: sinks,
            secrets: secrets, jira: ShownJira(),
        )
        let registry = CommandRegistry()
        settings = SettingsWindow(model: model, registry: registry)
        AppCommands.registerSettings(in: registry, settings: settings)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SectionPage(model: model, section: .jira))
    }

    private var siteField: NSTextField {
        get throws { try field { $0.placeholder == "acme.atlassian.net" } }
    }

    private var emailField: NSTextField {
        get throws { try field { $0.placeholder == "you@example.com" } }
    }

    private var tokenField: NSTextField {
        get throws { try field { $0 is NSSecureTextField } }
    }

    private func stored(_ key: SettingKey) -> String? {
        file.load().effective(key)?.text
    }

    private func field(where matches: (NSTextField) -> Bool) throws -> NSTextField {
        window.contentView?.layoutSubtreeIfNeeded()
        let found = textFields(in: window.contentView).first(where: matches)
        return try #require(found)
    }

    private func textFields(in view: NSView?) -> [NSTextField] {
        guard let view else { return [] }
        let own = (view as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? []
        return own + view.subviews.flatMap(textFields)
    }

    private func type(_ text: String, into field: NSTextField) async throws {
        #expect(window.makeFirstResponder(field))
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.selectAll(nil)
        editor.delete(nil)
        if !text.isEmpty { editor.insertText(text, replacementRange: editor.selectedRange()) }
        await settle(0.02)
    }

    private func leaveField() {
        window.makeFirstResponder(nil)
    }

    /// A nested run loop alone never resumes a main actor task that sleeps, so each turn also awaits.
    private func settle(_ seconds: TimeInterval) async {
        let end = Date.now + seconds
        repeat {
            turnRunLoop()
            try? await Task.sleep(for: .milliseconds(10))
        } while Date.now < end
    }

    /// SwiftUI applies view updates from the run loop, which an async function may not run itself.
    private func turnRunLoop() {
        RunLoop.main.run(until: .now + 0.01)
    }

    private func eventually(_ condition: () throws -> Bool) async rethrows -> Bool {
        let end = Date.now + 3
        while try !condition(), Date.now < end {
            await settle(0.02)
        }
        return try condition()
    }

    // Catches: the site is stored only on Return, so a site typed before the window closes is lost
    @Test func aTypedSiteIsStoredWithoutReturn() async throws {
        try await type("https://ACME.atlassian.net/browse/KEY-1", into: siteField)

        #expect(await eventually { stored("jira.site") == "acme.atlassian.net" })
        #expect(try await eventually { try siteField.stringValue == "acme.atlassian.net" })
    }

    // Catches: leaving the field waits for the pause, so an email typed right before a click elsewhere is lost
    @Test func leavingTheFieldStoresTheEmailBeforeThePause() async throws {
        try await type("me@x.com", into: emailField)
        leaveField()
        await settle(0.2)

        #expect(stored("jira.email") == "me@x.com")
    }

    // Catches: a refused value springs back under the user's typing, or stays in the field after the user leaves it
    @Test func aRefusedSiteStaysWhileTypingAndSpringsBackOnLeaving() async throws {
        try model.set("jira.site", to: "acme.atlassian.net")
        try await type("not a host", into: siteField)
        await settle(0.8)

        #expect(model.failures["jira.site"] != nil)
        #expect(try siteField.stringValue == "not a host")
        leaveField()
        #expect(try await eventually { try siteField.stringValue == "acme.atlassian.net" })
        #expect(stored("jira.site") == "acme.atlassian.net")
    }

    // Catches: clearing a field to type a new value resets the setting during the pause
    @Test func anEmptiedFieldResetsOnlyOnLeaving() async throws {
        try model.set("jira.site", to: "acme.atlassian.net")
        try await type("", into: siteField)
        await settle(0.8)

        #expect(stored("jira.site") == "acme.atlassian.net")
        leaveField()
        #expect(await eventually { stored("jira.site") == nil })
    }

    // Catches: a pasted token waits for a Save button and is lost when the window closes
    @Test func aPastedTokenIsSavedWithoutAButton() async throws {
        try model.set("jira.site", to: "acme.atlassian.net")
        try model.set("jira.email", to: "me@x.com")
        try await type("tok-1", into: tokenField)

        #expect(await eventually { secrets.tokens["me@x.com@acme.atlassian.net"] == "tok-1" })
        #expect(await eventually { model.hasJiraToken })
        #expect(try tokenField.stringValue.isEmpty)
    }

    // Catches: a token pasted before the site and the email exist is thrown away with only an error
    @Test func theTokenFieldWaitsForTheSiteAndTheEmail() async throws {
        #expect(try !tokenField.isEnabled)
        try model.set("jira.site", to: "acme.atlassian.net")
        try model.set("jira.email", to: "me@x.com")

        #expect(try await eventually { try tokenField.isEnabled })
    }
}

private extension NSTextField {
    var placeholder: String? {
        placeholderString ?? placeholderAttributedString?.string
    }
}
