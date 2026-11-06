import Foundation
import KelpieCore
@testable import KelpieUI
import Testing
import WebKit

/// A background that WebKit failed to start, loaded again while a page of the extension is open.
extension ExtensionUpdateTests {
    @Test("Catches: a restart that leaves an open page of the extension on the context it unloaded")
    func aRestartTakesTheOpenPagesAlong() async throws {
        try await installFirst()
        let script = try #require(file.package(id: id, version: "1.0")).appending(path: "background.js")
        let saved = try Data(contentsOf: script)
        try FileManager.default.removeItem(at: script)
        try await host.setEnabled(id, false)
        try await host.setEnabled(id, true)
        let failed = WKWebExtensionContext.Error.backgroundContentFailedToLoad.rawValue
        let failures = { self.host.errors(of: self.id).map { $0 as NSError }.filter { $0.domain == WKWebExtensionContext.errorDomain && $0.code == failed } }
        #expect(await eventually { !failures().isEmpty })
        let options = try host.optionsPage(of: id).absoluteString
        let page = try open(options)
        let place = try #require(workspace.place(of: page))
        try saved.write(to: script)

        #expect(await eventually { self.restored == [ClosedPage(location: options, place: place)] }, "restored \(restored)")
        #expect(commands.filter { $0.0 == CommandDescriptor.closeTerminal.id }.map(\.1) == [["terminal": String(page.rawValue), "force": "true"]])
        #expect(host.isLoaded(id))
    }
}
