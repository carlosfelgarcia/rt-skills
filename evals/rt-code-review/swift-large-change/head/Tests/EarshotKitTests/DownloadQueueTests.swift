import Foundation
import Testing
@testable import EarshotKit

struct DownloadQueueTests {
    private func item(_ number: Int, bytes: Int64 = 100) -> QueuedDownload {
        QueuedDownload(episodeID: Episode.ID("e\(number)"), expectedBytes: bytes, queuedAt: Sample.start)
    }

    @Test func appendIgnoresAnEpisodeThatIsQueued() {
        var queue = DownloadQueue()
        queue.append(item(1))
        queue.append(item(1, bytes: 999))

        #expect(queue.count == 1)
        #expect(queue.totalExpectedBytes == 100)
    }

    @Test func initDropsDuplicates() {
        let queue = DownloadQueue([item(1), item(2), item(1)])
        #expect(queue.items.map(\.episodeID.rawValue) == ["e1", "e2"])
    }

    @Test func pushFrontMovesAQueuedEpisode() {
        var queue = DownloadQueue([item(1), item(2), item(3)])
        queue.pushFront(item(3))

        #expect(queue.items.map(\.episodeID.rawValue) == ["e3", "e1", "e2"])
    }

    @Test func popFirstTakesInOrder() {
        var queue = DownloadQueue([item(1), item(2)])
        let first = queue.popFirst()
        let second = queue.popFirst()
        let third = queue.popFirst()
        #expect(first?.episodeID.rawValue == "e1")
        #expect(second?.episodeID.rawValue == "e2")
        #expect(third == nil)
    }

    @Test func removeReturnsTheEntry() {
        var queue = DownloadQueue([item(1), item(2, bytes: 250)])
        let removed = queue.remove(Episode.ID("e2"))
        let removedAgain = queue.remove(Episode.ID("e2"))
        #expect(removed?.expectedBytes == 250)
        #expect(removedAgain == nil)
        #expect(!queue.contains(Episode.ID("e2")))
    }

    @Test func moveToFront() {
        var queue = DownloadQueue([item(1), item(2)])
        let moved = queue.moveToFront(Episode.ID("e2"))
        let movedMissing = queue.moveToFront(Episode.ID("e9"))
        #expect(moved)
        #expect(!movedMissing)
        #expect(queue.items.first?.episodeID.rawValue == "e2")
    }
}
