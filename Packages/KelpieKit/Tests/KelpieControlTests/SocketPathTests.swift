@testable import KelpieControl
import Testing

struct SocketPathTests {
    private let home = "/Users/someone"

    @Test func pathsThatFitSunPathAreAccepted() throws {
        let path = "/" + String(repeating: "a", count: SocketPath.maxBytes - 1)

        #expect(try SocketPath(path).value == path)
    }

    @Test func pathsThatOverflowSunPathAreRejectedInsteadOfTruncated() {
        let path = "/" + String(repeating: "a", count: SocketPath.maxBytes)

        #expect(throws: SocketPathError.tooLong(bytes: SocketPath.maxBytes + 1)) {
            try SocketPath(path)
        }
    }

    @Test func environmentOverrideWinsSoEachCheckoutGetsItsOwnSocket() throws {
        let path = try SocketPath.resolve(environment: ["KELPIE_SOCKET": "/tmp/k.sock"], home: home, variant: .debug)

        #expect(path.value == "/tmp/k.sock")
    }

    @Test(arguments: [(BuildVariant.debug, "debug"), (.release, "release")])
    func defaultPathSeparatesBuildVariants(variant: BuildVariant, suffix: String) throws {
        let path = try SocketPath.resolve(environment: [:], home: home, variant: variant)

        #expect(path.value == "/Users/someone/Library/Application Support/Kelpie/control-\(suffix).sock")
    }

    @Test func overlongOverrideFailsLoudlyRatherThanFallingBack() {
        let override = "/" + String(repeating: "x", count: 200)

        #expect(throws: SocketPathError.tooLong(bytes: 201)) {
            try SocketPath.resolve(environment: ["KELPIE_SOCKET": override], home: home, variant: .debug)
        }
    }
}
