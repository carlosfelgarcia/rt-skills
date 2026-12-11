import Foundation
import Testing
@testable import EarshotKit

struct EvictionPlannerTests {
    private func candidate(_ number: Int, bytes: Int64, finishedDaysAgo: Double) -> EvictionCandidate {
        EvictionCandidate(
            record: DownloadRecord(
                episodeID: Episode.ID("e\(number)"),
                podcastID: Sample.harborID,
                fileName: "e\(number).mp3",
                byteCount: bytes,
                downloadedAt: Sample.start
            ),
            finishedAt: Sample.start.addingTimeInterval(-finishedDaysAgo * 86_400)
        )
    }

    @Test func nothingNeededRemovesNothing() {
        #expect(EvictionPlanner.victims(from: [candidate(1, bytes: 10, finishedDaysAgo: 1)], toFree: 0) == [])
    }

    @Test func oldestFinishedGoesFirst() {
        let candidates = [
            candidate(1, bytes: 100, finishedDaysAgo: 1),
            candidate(2, bytes: 100, finishedDaysAgo: 5),
            candidate(3, bytes: 100, finishedDaysAgo: 3),
        ]

        let victims = EvictionPlanner.victims(from: candidates, toFree: 150)

        #expect(victims?.map(\.episodeID.rawValue) == ["e2", "e3"])
    }

    @Test func stopsAsSoonAsEnoughIsFreed() {
        let candidates = [
            candidate(1, bytes: 500, finishedDaysAgo: 2),
            candidate(2, bytes: 100, finishedDaysAgo: 1),
        ]

        #expect(EvictionPlanner.victims(from: candidates, toFree: 400)?.count == 1)
    }

    @Test func notEnoughCandidatesGivesNil() {
        let candidates = [candidate(1, bytes: 100, finishedDaysAgo: 1)]
        #expect(EvictionPlanner.victims(from: candidates, toFree: 101) == nil)
        #expect(EvictionPlanner.victims(from: [], toFree: 1) == nil)
    }

    @Test func tiesGoToTheLargerFile() {
        let candidates = [
            candidate(1, bytes: 100, finishedDaysAgo: 2),
            candidate(2, bytes: 300, finishedDaysAgo: 2),
        ]

        #expect(EvictionPlanner.victims(from: candidates, toFree: 50)?.map(\.episodeID.rawValue) == ["e2"])
    }
}
