import Foundation
import KelpieCore
import Testing

struct CloneRequestTests {
    @Test(arguments: [
        ("git@github.com:acme/app.git", "app"),
        ("https://github.com/acme/web-app", "web-app"),
        ("https://github.com/acme/web-app/", "web-app"),
        ("ssh://git@host:22/acme/tool.git", "tool"),
        ("file:///tmp/repos/demo.git", "demo"),
    ])
    func theFolderIsTheRepositorysName(url: String, name: String) {
        #expect(CloneRequest.folderName(of: url) == name)
    }

    @Test(arguments: ["", "app", "/tmp/app", "ext::sh -c x", "-oProxyCommand=x", "http://github.com/acme/app", "https://github.com/acme/..", "https://a b/c"])
    func aURLKelpieWouldNotCloneIsRefused(url: String) {
        #expect(CloneRequest.folderName(of: url) == nil)
    }

    @Test func aRequestNeedsAURLAndAReason() throws {
        let date = Date(timeIntervalSince1970: 1)

        let request = try CloneRequest(arguments: ["url": " git@github.com:acme/app.git ", "reason": "ACME-12 lives there"], at: date)

        #expect(request == CloneRequest(url: "git@github.com:acme/app.git", reason: "ACME-12 lives there", raised: date))
        #expect(throws: CommandError.self) { try CloneRequest(arguments: ["url": "git@github.com:acme/app.git"]) }
        #expect(throws: CommandError.self) { try CloneRequest(arguments: ["url": "nope", "reason": "r"]) }
        #expect(throws: CommandError.self) { try CloneRequest(arguments: ["url": "git@github.com:acme/app.git", "reason": "r", "path": "/x"]) }
    }

    @Test func oneRepositoryMatchesWithOrWithoutItsSuffix() {
        #expect(CloneRequest.sameRepository("https://github.com/Acme/App.git", "https://github.com/acme/app/"))
        #expect(!CloneRequest.sameRepository("git@github.com:acme/app.git", "git@github.com:acme/api.git"))
    }

    @Test(arguments: [
        (SettingValue?.none, String?.none),
        (.string("~/Workspace"), "/Users/me/Workspace"),
        (.string("~"), "/Users/me"),
        (.string("/Volumes/code"), "/Volumes/code"),
        (.string("relative/folder"), nil),
    ])
    func theProjectsFolderExpandsTheHomeFolder(value: SettingValue?, expected: String?) {
        let values = SettingValues(stored: value.map { [SettingDescriptor.projectsFolder.key: $0] } ?? [:])

        #expect(ProjectsFolder.path(values: values, home: "/Users/me") == expected)
    }

    @Test func aCloneEventCarriesNoTerminal() {
        let event = WorkerEvent(.clone, terminal: nil, details: ["decision": "granted", "project": "app", "url": "git@github.com:acme/app.git"])

        #expect(event.line == "clone decision=granted project=app url=git@github.com:acme/app.git")
    }
}
