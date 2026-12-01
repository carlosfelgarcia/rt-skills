import Foundation
import Testing
@testable import EarshotKit

struct LibraryControllerDownloadTests {
    @Test func downloadStoresTheFileAndCountsItsBytes() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let episodeID = Sample.episode(1).id
        await harness.downloader.setSize(1_200, for: Sample.episode(1).enclosure.url)

        try await harness.controller.download(episodeID)
        try await harness.waitForDownloads()

        let file = try #require(await harness.controller.localFile(for: episodeID))
        #expect(FileManager.default.fileExists(atPath: file.path))
        let status = await harness.controller.status
        #expect(status.usedBytes == 1_200)
        #expect(status.reservedBytes == 0)
        let saved = try #require(harness.store.snapshot(for: Sample.account.id))
        #expect(saved.downloads.map(\.episodeID) == [episodeID])
    }

    @Test func downloadingTwiceQueuesOnce() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let url = Sample.episode(1).enclosure.url
        await harness.downloader.hold(url)

        try await harness.controller.download(Sample.episode(1).id)
        try await harness.controller.download(Sample.episode(1).id)
        await harness.downloader.release(url)
        try await harness.waitForDownloads()

        #expect(await harness.downloader.requestCount(for: url) == 1)
    }

    @Test func atMostTwoDownloadsRunAtOnce() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...3))
        for number in 1...3 {
            await harness.downloader.hold(Sample.episode(number).enclosure.url)
            try await harness.controller.download(Sample.episode(number).id)
        }

        let status = await harness.controller.status
        #expect(status.downloadingCount == 2)
        #expect(status.queuedCount == 1)
        #expect(status.reservedBytes == 3_000)

        for number in 1...3 {
            await harness.downloader.release(Sample.episode(number).enclosure.url)
        }
        try await harness.waitForDownloads()
        #expect(await harness.controller.status.usedBytes == 3_000)
    }

    @Test func downloadThatDoesNotFitThrowsStorageFull() async throws {
        let harness = try await Harness.make(limit: StorageLimit(bytes: 1_500))
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()

        await #expect(throws: LibraryError.storageFull(needed: 1_000, available: 500)) {
            try await harness.controller.download(Sample.episode(2).id)
        }
    }

    @Test func downloadMakesRoomByRemovingPlayedEpisodes() async throws {
        let harness = try await Harness.make(limit: StorageLimit(bytes: 2_500))
        try await harness.subscribe(Sample.feed(episodes: 1...3))
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.controller.download(Sample.episode(2).id)
        try await harness.waitForDownloads()
        let firstFile = try #require(await harness.controller.localFile(for: Sample.episode(1).id))
        try await harness.controller.markPlayed(Sample.episode(1).id)

        try await harness.controller.download(Sample.episode(3).id)
        try await harness.waitForDownloads()

        let states = await harness.controller.episodeSummaries(for: Sample.harborID).map(\.downloadState)
        #expect(states == [.downloaded, .downloaded, .notDownloaded])
        #expect(!FileManager.default.fileExists(atPath: firstFile.path))
        #expect(await harness.controller.status.usedBytes == 2_000)
    }

    @Test func unknownSizeHoldsTheEstimate() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1, bytes: nil))
        let url = Sample.episode(1, bytes: nil).enclosure.url
        await harness.downloader.hold(url)

        try await harness.controller.download(Sample.episode(1).id)

        #expect(await harness.controller.status.reservedBytes == LibraryController.unknownSizeEstimate)
        await harness.downloader.release(url)
        try await harness.waitForDownloads()
        #expect(await harness.controller.status.reservedBytes == 0)
    }

    @Test func cancellingAQueuedDownloadReleasesItsSpace() async throws {
        let harness = try await Harness.make(maxConcurrentDownloads: 1)
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        await harness.downloader.hold(Sample.episode(1).enclosure.url)
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.controller.download(Sample.episode(2).id)

        await harness.controller.cancelDownload(Sample.episode(2).id)

        let status = await harness.controller.status
        #expect(status.queuedCount == 0)
        #expect(status.reservedBytes == 1_000)
        await harness.downloader.release(Sample.episode(1).enclosure.url)
        try await harness.waitForDownloads()
    }

    @Test func cancellingARunningDownloadDropsIt() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let url = Sample.episode(1).enclosure.url
        await harness.downloader.hold(url)
        try await harness.controller.download(Sample.episode(1).id)

        await harness.controller.cancelDownload(Sample.episode(1).id)
        await harness.downloader.release(url)
        try await harness.waitForDownloads()

        let summary = try #require(await harness.controller.episodeSummaries(for: Sample.harborID).first)
        #expect(summary.downloadState == .notDownloaded)
        #expect(await harness.controller.status.reservedBytes == 0)
    }

    @Test func pauseReturnsRunningDownloadsToTheQueue() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let url = Sample.episode(1).enclosure.url
        await harness.downloader.hold(url)
        try await harness.controller.download(Sample.episode(1).id)

        await harness.controller.pauseDownloads()
        await harness.downloader.release(url)
        try await harness.waitUntil { $0.downloadingCount == 0 }

        let paused = await harness.controller.status
        #expect(paused.isPaused)
        #expect(paused.queuedCount == 1)
        #expect(paused.reservedBytes == 1_000)

        await harness.controller.resumeDownloads()
        try await harness.waitForDownloads()
        #expect(await harness.controller.localFile(for: Sample.episode(1).id) != nil)
    }

    @Test func interruptedDownloadContinuesFromItsResumeData() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let url = Sample.episode(1).enclosure.url
        let partial = Data("partial".utf8)
        await harness.downloader.failNext(url, with: [DownloadError.interrupted(resumeData: partial)])

        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()
        let failed = try #require(await harness.controller.episodeSummaries(for: Sample.harborID).first)
        #expect(failed.downloadState == .failed(.offline))
        #expect(await harness.controller.status.reservedBytes == 0)

        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()

        #expect(await harness.downloader.requests.last?.resumeData == partial)
        let done = try #require(await harness.controller.episodeSummaries(for: Sample.harborID).first)
        #expect(done.downloadState == .downloaded)
    }

    @Test func removeDownloadDeletesTheFile() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()
        let file = try #require(await harness.controller.localFile(for: Sample.episode(1).id))

        await harness.controller.removeDownload(Sample.episode(1).id)

        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(await harness.controller.localFile(for: Sample.episode(1).id) == nil)
        #expect(await harness.controller.status.usedBytes == 0)
    }

    @Test func markPlayedRemovesTheDownloadWhenSetTo() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        await harness.controller.setDeletePlayedDownloads(true)
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()

        try await harness.controller.markPlayed(Sample.episode(1).id)

        #expect(await harness.controller.localFile(for: Sample.episode(1).id) == nil)
    }

    @Test func queuedDownloadsStartAgainAfterSignIn() async throws {
        let store = InMemoryLibraryStore()
        let first = try await Harness.make(store: store, maxConcurrentDownloads: 1)
        try await first.subscribe(Sample.feed(episodes: 1...2))
        await first.downloader.hold(Sample.episode(1).enclosure.url)
        try await first.controller.download(Sample.episode(1).id)
        try await first.controller.download(Sample.episode(2).id)

        let second = try await Harness.make(store: store)
        try await second.waitForDownloads()

        let states = await second.controller.episodeSummaries(for: Sample.harborID).map(\.downloadState)
        #expect(states == [.downloaded, .downloaded])
        await first.downloader.release(Sample.episode(1).enclosure.url)
    }

    @Test func overviewGroupsDownloadsByState() async throws {
        let harness = try await Harness.make(maxConcurrentDownloads: 1)
        try await harness.subscribe(Sample.feed(episodes: 1...3))
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()
        await harness.downloader.hold(Sample.episode(2).enclosure.url)
        try await harness.controller.download(Sample.episode(2).id)
        try await harness.controller.download(Sample.episode(3).id)

        let overview = await harness.controller.downloadOverview()

        #expect(overview.downloaded.map(\.id) == [Sample.episode(1).id])
        #expect(overview.downloading.map(\.id) == [Sample.episode(2).id])
        #expect(overview.queued.map(\.id) == [Sample.episode(3).id])
        await harness.downloader.release(Sample.episode(2).enclosure.url)
        try await harness.waitForDownloads()
    }
}
