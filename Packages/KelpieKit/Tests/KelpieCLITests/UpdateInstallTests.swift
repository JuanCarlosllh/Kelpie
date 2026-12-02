import Foundation
@testable import KelpieCLI
import KelpieUpdate
import Testing

struct UpdateInstallTests {
    @Test func theAppsArgumentsParseAsTheHelperCommand() throws {
        let arguments = HelperInstaller.arguments(
            pid: 4242, app: URL(fileURLWithPath: "/Applications/Kelpie.app"), staged: URL(fileURLWithPath: "/tmp/x/Kelpie.app"), inBackground: true,
        )
        let command = try #require(Kelpie.parseAsRoot(arguments) as? UpdateInstall)
        #expect(command.pid == 4242)
        #expect(command.app == "/Applications/Kelpie.app")
        #expect(command.staged == "/tmp/x/Kelpie.app")
        #expect(command.background)
    }
}
