import KelpieCore
import Testing

/// Command errors carry argument values such as paths and names, which the log must never show in public.
struct LoggedErrorTests {
    @Test func theKindNamesTheTypeAndCaseWithoutTheValues() {
        #expect(LoggedError.kind(of: FileChangeError.nameTaken("secret.txt")) == "FileChangeError.nameTaken")
        #expect(LoggedError.kind(of: FileChangeError.missing("/Users/me/secret")) == "FileChangeError.missing")
        #expect(LoggedError.kind(of: CommandError.invalidArguments("/Users/me is outside")) == "CommandError.invalidArguments")
    }

    @Test func aCaseWithoutValuesIsNamedByItsType() {
        #expect(LoggedError.kind(of: FileChangeError.emptyName) == "FileChangeError")
    }
}
