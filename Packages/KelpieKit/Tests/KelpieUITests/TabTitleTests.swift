@testable import KelpieUI
import Testing

struct TabTitleTests {
    @Test(arguments: [
        ("~/o/w/L/acme-endpoint-datasets", "acme-endpoint-datasets"),
        ("/usr/local/bin/", "bin"),
        ("~", "~"),
        ("/", "/"),
    ])
    func aPathTitleShowsItsLastFolderSoSiblingWorktreesStayApart(title: String, short: String) {
        #expect(TabTitle.short(title) == short)
    }

    @Test(arguments: ["vim ~/notes/today.md", "npm run dev", "Terminal", ""])
    func anyOtherTitleStaysWhole(title: String) {
        #expect(TabTitle.short(title) == title)
    }
}
