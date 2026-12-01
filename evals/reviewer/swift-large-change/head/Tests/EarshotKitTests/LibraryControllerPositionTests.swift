import Foundation
import Testing
@testable import EarshotKit

struct LibraryControllerPositionTests {
    @Test func savedPositionIsSentToTheServer() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))

        try await harness.controller.savePosition(600, for: Sample.episode(1).id)
        try await harness.controller.uploadPendingPositions()

        let sent = await harness.client.uploadedPositions
        #expect(sent.map(\.seconds) == [600])
        #expect(await harness.controller.status.pendingPositionCount == 0)
    }

    @Test func positionIsClampedToTheEpisode() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))

        try await harness.controller.savePosition(99_999, for: Sample.episode(1).id)
        #expect(await harness.controller.episodeSummaries(for: Sample.harborID).first?.position?.seconds == 1_800)

        try await harness.controller.savePosition(-5, for: Sample.episode(1).id)
        #expect(await harness.controller.episodeSummaries(for: Sample.harborID).first?.position?.seconds == 0)
    }

    @Test func positionThatIsNotANumberIsRejected() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))

        await #expect(throws: LibraryError.invalidPosition) {
            try await harness.controller.savePosition(.nan, for: Sample.episode(1).id)
        }
    }

    @Test func positionForAnUnknownEpisodeThrows() async throws {
        let harness = try await Harness.make()
        await #expect(throws: LibraryError.unknownEpisode(Sample.episode(9).id)) {
            try await harness.controller.savePosition(10, for: Sample.episode(9).id)
        }
    }

    @Test func positionsSavedCloseTogetherGoInOneRequest() async throws {
        let harness = try await Harness.make(positionUploadDelay: .milliseconds(50))
        try await harness.subscribe(Sample.feed(episodes: 1...2))

        try await harness.controller.savePosition(100, for: Sample.episode(1).id)
        try await harness.controller.savePosition(200, for: Sample.episode(2).id)
        try await harness.controller.uploadPendingPositions()

        #expect(await harness.client.uploads.count == 1)
        #expect(await harness.client.uploadedPositions.count == 2)
    }

    @Test func markPlayedSendsAFinishedPosition() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))

        try await harness.controller.markPlayed(Sample.episode(1).id)
        try await harness.controller.uploadPendingPositions()

        let sent = try #require(await harness.client.uploadedPositions.last)
        #expect(sent.isFinished)
        #expect(await harness.controller.subscriptionSummaries().first?.unplayedCount == 0)
    }

    @Test func pendingPositionsAreSavedAndSentAfterSignIn() async throws {
        let store = InMemoryLibraryStore()
        let first = try await Harness.make(store: store, positionUploadDelay: .seconds(60))
        try await first.subscribe(Sample.feed(episodes: 1...1))
        try await first.controller.savePosition(300, for: Sample.episode(1).id)
        #expect(store.snapshot(for: Sample.account.id)?.pendingPositionIDs == [Sample.episode(1).id])

        let second = try await Harness.make(store: store)
        try await second.controller.uploadPendingPositions()

        #expect(await second.client.uploadedPositions.map(\.seconds) == [300])
    }
}
