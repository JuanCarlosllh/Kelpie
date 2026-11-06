import Foundation
@testable import KelpieCore
import Testing

struct ExtensionUpdateRulesTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test("Catches: a check every launch, a check that never comes again, or a clock set back that stops checks for good", arguments: [
        (nil, true), (-23 * 3600.0, false), (-24 * 3600.0, true), (-30 * 3600.0, true), (3600.0, true),
    ])
    func aCheckIsDueOnceADay(offset: Double?, due: Bool) {
        #expect(ExtensionUpdateRules.isDue(lastChecked: offset.map { now.addingTimeInterval($0) }, now: now) == due)
    }

    @Test("Catches: a downgrade installed, the same version installed again, or 1.10 read as older than 1.9", arguments: [
        ("2.0", "1.9", true), ("1.10", "1.9", true), ("1.0.1", "1.0", true), ("1.0", "1.0.0", false),
        ("1.0", "1.0", false), ("1.9", "1.10", false), ("2026.1103.1743", "2026.1029.1200", true),
    ])
    func onlyAHigherVersionIsNewer(version: String, installed: String, newer: Bool) {
        #expect(ExtensionUpdateRules.isNewer(version, than: installed) == newer)
    }

    @Test("Catches: an approval without grant=all, or a grant=all that approves no named update")
    func anApprovalNamesAnExtensionAndGrantsAll() throws {
        let id = "ddkjiahejlhfcafbddmgiahcphecmpfh"

        #expect(try ExtensionUpdateRequest(arguments: [:]).approve == nil)
        #expect(try ExtensionUpdateRequest(arguments: ["extension": id, "grant": "all"]).approve == id)
        for arguments in [["extension": id], ["extension": id, "grant": "some"], ["grant": "all"], ["extension": "x", "grant": "all"], ["force": "true"]] {
            #expect(throws: CommandError.self) { try ExtensionUpdateRequest(arguments: arguments) }
        }
    }

    @Test("Catches: a reviewed version dropped from a store install, or one that a path or a bad version could carry")
    func aStoreInstallCarriesTheVersionItsSheetShowed() throws {
        let id = "ddkjiahejlhfcafbddmgiahcphecmpfh"

        #expect(try ExtensionInstallRequest(arguments: ["store": id, "grant": "all", "version": "1.2.3"]).version == "1.2.3")
        #expect(try ExtensionInstallRequest(arguments: ["store": id, "grant": "all"]).version == nil)
        #expect(throws: CommandError.self) { try ExtensionInstallRequest(arguments: ["path": "/tmp/x", "grant": "all", "version": "1.0"]) }
        #expect(throws: CommandError.self) { try ExtensionInstallRequest(arguments: ["store": id, "grant": "all", "version": "../1"]) }
    }

    @Test("Catches: a store version too big for an Int, or with a non-number part, read as newer than every installed version", arguments: [
        "99999999999999999999999", "1.x", "1.-1", "abc",
    ])
    func aVersionThatIsNotNumbersIsNotNewer(version: String) {
        #expect(!ExtensionUpdateRules.isNewer(version, than: "1.0"))
    }

    @Test("Catches: a last number after zeros dropped, so 1.0.0.1 never counts as newer than 1.0")
    func aLaterNumberAfterZerosIsNewer() {
        #expect(ExtensionUpdateRules.isNewer("1.0.0.1", than: "1.0"))
        #expect(!ExtensionUpdateRules.isNewer("1.0", than: "1.0.0.1"))
    }

    @Test("Catches: an approval that names a path or a short id, which would reach the package folder lookup", arguments: [
        "../ddkjiahejlhfcafbddmgiahcphecmpfh", "ddkjiahejlhfcafbddmgiahcphecmpfh/", "", "ddkjiahejlhfcafbddmgiahcphecmpf",
        "qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq",
    ])
    func anApprovalNamesOnlyAnExtensionID(id: String) {
        #expect(throws: CommandError.self) { try ExtensionUpdateRequest(arguments: ["extension": id, "grant": "all"]) }
    }

    @Test("Catches: grant=all in another spelling taken as a grant", arguments: ["ALL", "All", "true", "yes", "*", ""])
    func onlyTheExactGrantApproves(grant: String) {
        #expect(throws: CommandError.self) {
            try ExtensionUpdateRequest(arguments: ["extension": "ddkjiahejlhfcafbddmgiahcphecmpfh", "grant": grant])
        }
    }

    @Test("Catches: a pinned version that is not a version, or a store install with a pin and no grant", arguments: [
        "", "1.0.0-beta", "1.2.3.4.5", " 1.0", "1.0\n", "1..0", "v1", "1.0.0 ",
    ])
    func aStorePinTakesOnlyAVersion(version: String) {
        let id = "ddkjiahejlhfcafbddmgiahcphecmpfh"

        #expect(throws: CommandError.self) { try ExtensionInstallRequest(arguments: ["store": id, "grant": "all", "version": version]) }
    }

    @Test("Catches: a version pin that lets an install without grant=all through")
    func aPinDoesNotReplaceTheGrant() {
        #expect(throws: CommandError.self) {
            try ExtensionInstallRequest(arguments: ["store": "ddkjiahejlhfcafbddmgiahcphecmpfh", "version": "1.0"])
        }
    }
}
