@testable import KelpieUI
import Testing

/// The name is what the user scans for, so the folder gives way first, then the counts, and nothing ever wraps.
struct ChangeRowFitTests {
    @Test func aWideRowShowsTheFolderAndTheCounts() {
        let fit = ChangeRowFit(width: 340, name: 170, folder: 30, counts: 20)
        #expect(fit.showsFolder)
        #expect(fit.showsCounts)
    }

    @Test func aNarrowRowWithALongNameDropsTheFolderAndKeepsTheCounts() {
        let fit = ChangeRowFit(width: 160, name: 170, folder: 30, counts: 20)
        #expect(!fit.showsFolder)
        #expect(fit.showsCounts)
    }

    @Test func aRowWithoutRoomForTheShortestNameDropsTheCountsToo() {
        let fit = ChangeRowFit(width: 90, name: 170, folder: 30, counts: 40)
        #expect(!fit.showsFolder)
        #expect(!fit.showsCounts)
    }

    @Test func aShortNameKeepsItsFolderInANarrowRow() {
        let fit = ChangeRowFit(width: 160, name: 60, folder: 30, counts: 20)
        #expect(fit.showsFolder)
        #expect(fit.showsCounts)
    }

    @Test func aLongFolderShowsTruncatedWhenItsShortestPartFits() {
        let fit = ChangeRowFit(width: 160, name: 60, folder: 200, counts: 20)
        #expect(fit.showsFolder)
        #expect(!ChangeRowFit(width: 120, name: 60, folder: 200, counts: 20).showsFolder)
    }

    @Test func aRowWithoutAFolderOrCountsShowsNeither() {
        let fit = ChangeRowFit(width: 340, name: 60, folder: 0, counts: 0)
        #expect(!fit.showsFolder)
        #expect(!fit.showsCounts)
    }
}
