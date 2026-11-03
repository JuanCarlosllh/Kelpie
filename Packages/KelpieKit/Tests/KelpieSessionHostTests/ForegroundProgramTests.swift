import Darwin
@testable import KelpieSessionHost
import Testing

struct ForegroundProgramTests {
    /// A shell or a multiplexer in front waits for the user, so only another program counts as running.
    @Test(arguments: [
        (Int32(100), [Int32(100): "zsh"], "/bin/zsh", String?.none),
        (200, [200: "sleep"], "/bin/zsh", "sleep"),
        (300, [300: "bash", 301: "claude"], "/bin/zsh", "claude"),
        (400, [400: "tmux"], "/bin/zsh", nil),
        (500, [500: "screen"], "/bin/zsh", nil),
        (600, [600: "ysh"], "/opt/homebrew/bin/ysh", nil),
        (700, [700: "bash", 705: "node", 702: "npm"], "/bin/zsh", "npm"),
        (800, [805: "cc", 810: "ld", 800: "make"], "/bin/zsh", "make"),
        (900, [:], "/bin/zsh", nil),
    ])
    func theLeaderNamesTheProgramUnlessItIsQuietThenTheLowestBusyPid(leader: Int32, members: [Int32: String], shell: String, expected: String?) {
        let listed = members.map { (pid: pid_t($0.key), name: $0.value) }

        #expect(ForegroundProgram.name(leader: leader, members: listed, shell: shell) == expected)
    }
}
