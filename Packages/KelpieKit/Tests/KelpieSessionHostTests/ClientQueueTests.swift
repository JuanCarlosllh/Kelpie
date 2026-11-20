@testable import KelpieSessionHost
import Testing

struct ClientQueueTests {
    private func frame(_ byte: UInt8, count: Int) -> [UInt8] {
        [UInt8](repeating: byte, count: count)
    }

    @Test func theBacklogCountsWhatIsNotSentYetAndFramesLeaveInOrder() {
        let client = Client(fd: -1)
        client.append([frame(1, count: 10), frame(2, count: 20)])
        client.append([frame(3, count: 5)])
        #expect(client.backlog == 35)

        client.sent = 4
        #expect(client.backlog == 31)
        #expect(client.next == frame(1, count: 10))
        client.finishNext()
        #expect(client.sent == 0)
        #expect(client.backlog == 25)
        #expect(client.next == frame(2, count: 20))
        client.finishNext()
        client.finishNext()
        #expect(client.next == nil)
        #expect(client.backlog == 0)

        client.append([frame(4, count: 7)])
        #expect(client.next == frame(4, count: 7))
        #expect(client.backlog == 7)
    }

    @Test func aSnapshotReplacesTheBacklogButKeepsTheFrameAlreadyStartedSoTheStreamStaysWhole() {
        let client = Client(fd: -1)
        client.append([frame(1, count: 10), frame(2, count: 20), frame(3, count: 30)])
        client.finishNext()
        client.sent = 6

        client.replaceBacklog(with: [frame(9, count: 100)])

        #expect(client.next == frame(2, count: 20))
        #expect(client.backlog == 114)
        client.finishNext()
        #expect(client.next == frame(9, count: 100))
    }

    @Test func aNewRelayStartsFromTheSnapshotAlone() {
        let client = Client(fd: -1)
        client.append([frame(1, count: 10)])
        client.sent = 3

        client.start(with: [frame(9, count: 100)])

        #expect(client.sent == 0)
        #expect(client.next == frame(9, count: 100))
        #expect(client.backlog == 100)
    }
}
