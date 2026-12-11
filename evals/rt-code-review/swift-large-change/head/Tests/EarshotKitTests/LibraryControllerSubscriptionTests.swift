import Foundation
import Testing
@testable import EarshotKit

struct LibraryControllerSubscriptionTests {
    @Test func subscribeAddsThePodcastAndItsEpisodes() async throws {
        let harness = try await Harness.make()
        let id = try await harness.subscribe(Sample.feed(episodes: 1...3))

        #expect(id == Sample.harborID)
        #expect(await harness.client.subscribed == [Sample.harborID])
        let rows = await harness.controller.subscriptionSummaries()
        #expect(rows.map(\.title) == ["Harbor Hours"])
        #expect(rows.first?.episodeCount == 3)
        #expect(rows.first?.unplayedCount == 3)
        let episodes = await harness.controller.episodeSummaries(for: id)
        #expect(episodes.map(\.title) == ["Episode 3", "Episode 2", "Episode 1"])
    }

    @Test func subscribingTwiceToOneFeedKeepsOneSubscription() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        let again = try await harness.controller.subscribe(to: URL(string: "feed://FEEDS.example.com/harbor.xml")!)

        #expect(again == Sample.harborID)
        #expect(await harness.client.fetchCount == 1)
        #expect(await harness.controller.subscriptionSummaries().count == 1)
    }

    @Test func subscribeIsSavedForTheNextSignIn() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))

        let saved = try #require(harness.store.snapshot(for: Sample.account.id))
        #expect(saved.subscriptions.map(\.id) == [Sample.harborID])
        #expect(saved.subscriptions.first?.etag != nil)
        #expect(saved.episodes.count == 2)
    }

    @Test func subscribeWhenSignedOutThrows() async throws {
        let harness = try await Harness.make(signIn: false)
        await harness.client.serve(Sample.feed(episodes: 1...1), at: Sample.harborURL)

        await #expect(throws: LibraryError.signedOut) {
            try await harness.controller.subscribe(to: Sample.harborURL)
        }
    }

    @Test func subscribeRejectsAnAddressThatIsNotAFeed() async throws {
        let harness = try await Harness.make()
        await #expect(throws: LibraryError.self) {
            try await harness.controller.subscribe(to: URL(string: "mailto:host@example.com")!)
        }
    }

    @Test func refreshAddsNewEpisodesAndSendsTheEtag() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        let firstEtag = await harness.client.etags[Sample.harborURL]
        await harness.client.serve(Sample.feed(episodes: 1...4), at: Sample.harborURL)

        try await harness.controller.refresh(Sample.harborID)

        #expect(await harness.client.fetches.last?.etag == firstEtag)
        #expect(await harness.controller.episodeSummaries(for: Sample.harborID).count == 4)
    }

    @Test func refreshOfAnUnchangedFeedKeepsTheEpisodes() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        harness.clock.advance(by: 3_600)

        try await harness.controller.refresh(Sample.harborID)

        let row = try #require(await harness.controller.subscriptionSummaries().first)
        #expect(row.episodeCount == 2)
        #expect(row.lastRefreshedAt == Sample.start.addingTimeInterval(3_600))
    }

    @Test func failedRefreshIsRecordedOnTheSubscription() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        await harness.client.failNextFetches(with: [APIError.offline])

        await #expect(throws: APIError.offline) {
            try await harness.controller.refresh(Sample.harborID)
        }

        let row = try #require(await harness.controller.subscriptionSummaries().first)
        #expect(row.lastError?.reason == .offline)
        let saved = try #require(harness.store.snapshot(for: Sample.account.id)?.subscriptions.first)
        #expect(saved.consecutiveFailures == 1)
    }

    @Test func refreshWithNewEpisodesClearsAnEarlierFailure() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        await harness.client.failNextFetches(with: [APIError.status(503)])
        _ = try? await harness.controller.refresh(Sample.harborID)
        await harness.client.serve(Sample.feed(episodes: 1...3), at: Sample.harborURL)

        try await harness.controller.refresh(Sample.harborID)

        let row = try #require(await harness.controller.subscriptionSummaries().first)
        #expect(row.lastError == nil)
        #expect(row.episodeCount == 3)
    }

    @Test func refreshAllReadsOnlyTheFeedsThatAreDue() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        try await harness.subscribe(Sample.feed(Sample.ridgeID, title: "Ridge Line", episodes: 1...1), at: Sample.ridgeURL)
        let before = await harness.client.fetchCount

        await harness.controller.refreshAll()
        #expect(await harness.client.fetchCount == before)

        harness.clock.advance(by: 31 * 60)
        await harness.controller.refreshAll()
        #expect(await harness.client.fetchCount == before + 2)
    }

    @Test func pullToRefreshReadsEveryFeed() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let before = await harness.client.fetchCount

        await harness.controller.refreshAll(includingNotDue: true)

        #expect(await harness.client.fetchCount == before + 1)
    }

    @Test func autoDownloadQueuesOnlyTheNewEpisodes() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        try await harness.controller.setAutoDownload(true, for: Sample.harborID)
        await harness.client.serve(Sample.feed(episodes: 1...3), at: Sample.harborURL)

        try await harness.controller.refresh(Sample.harborID)
        try await harness.waitForDownloads()

        let states = await harness.controller.episodeSummaries(for: Sample.harborID).map(\.downloadState)
        #expect(states == [.downloaded, .notDownloaded, .notDownloaded])
    }

    @Test func unsubscribeRemovesEpisodesAndDownloads() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        let episodeID = Sample.episode(1).id
        try await harness.controller.download(episodeID)
        try await harness.waitForDownloads()
        let file = try #require(await harness.controller.localFile(for: episodeID))

        try await harness.controller.unsubscribe(from: Sample.harborID)

        #expect(await harness.controller.subscriptionSummaries().isEmpty)
        #expect(await harness.controller.episodeSummaries(for: Sample.harborID).isEmpty)
        #expect(await harness.controller.status.usedBytes == 0)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(await harness.client.subscribed.isEmpty)
    }

    @Test func setAutoDownloadForAnUnknownPodcastThrows() async throws {
        let harness = try await Harness.make()
        await #expect(throws: LibraryError.notSubscribed(Sample.ridgeID)) {
            try await harness.controller.setAutoDownload(true, for: Sample.ridgeID)
        }
    }

    @Test func signOutRemovesTheLibraryAndItsFiles() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()
        let file = try #require(await harness.controller.localFile(for: Sample.episode(1).id))

        await harness.controller.signOut()

        #expect(await harness.controller.status == .signedOut)
        #expect(harness.store.snapshot(for: Sample.account.id) == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func signInRestoresTheSavedLibrary() async throws {
        let store = InMemoryLibraryStore()
        let first = try await Harness.make(store: store)
        try await first.subscribe(Sample.feed(episodes: 1...2))

        let second = try await Harness.make(store: store)

        #expect(await second.controller.subscriptionSummaries().map(\.id) == [Sample.harborID])
        #expect(await second.controller.status.subscriptionCount == 1)
    }

    @Test func statusUpdatesStartWithTheCurrentStatus() async throws {
        let harness = try await Harness.make()
        var iterator = await harness.controller.updates().makeAsyncIterator()
        let first = await iterator.next()
        #expect(first?.accountID == Sample.account.id)
        #expect(first?.subscriptionCount == 0)
    }
}
