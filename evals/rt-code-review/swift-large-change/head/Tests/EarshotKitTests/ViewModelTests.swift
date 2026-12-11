import Foundation
import Testing
@testable import EarshotKit

@MainActor
struct ViewModelTests {
    @Test func subscribeClearsTheAddressAndShowsTheRow() async throws {
        let harness = try await Harness.make()
        await harness.client.serve(Sample.feed(episodes: 1...2), at: Sample.harborURL)
        let model = LibraryViewModel(library: harness.controller)
        model.feedAddress = "feeds.example.com/harbor.xml"

        await model.subscribe()

        #expect(model.feedAddress.isEmpty)
        #expect(model.message == nil)
        #expect(model.rows.map(\.title) == ["Harbor Hours"])
        #expect(model.subtitle(for: model.rows[0]) == "2 unplayed")
    }

    @Test func failedSubscribeKeepsTheAddressAndShowsAMessage() async throws {
        let harness = try await Harness.make()
        await harness.client.failNextFetches(with: [APIError.offline])
        let model = LibraryViewModel(library: harness.controller)
        model.feedAddress = "feeds.example.com/harbor.xml"

        await model.subscribe()

        #expect(model.feedAddress == "feeds.example.com/harbor.xml")
        #expect(model.message == "You're offline. Try again when you're connected.")
        #expect(!model.isSubscribing)
    }

    @Test func blankAddressCannotSubscribe() async throws {
        let harness = try await Harness.make()
        let model = LibraryViewModel(library: harness.controller)
        model.feedAddress = "   "
        #expect(!model.canSubscribe)
    }

    @Test func detailShowsEpisodesAndTheirActions() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        let model = PodcastDetailViewModel(podcastID: Sample.harborID, library: harness.controller)

        await model.perform(.download, on: Sample.episode(2).id)
        try await harness.waitForDownloads()
        await model.reload()

        #expect(model.title == "Harbor Hours")
        #expect(model.episodes.map { model.action(for: $0) } == [.remove, .download])
        model.filter = .downloaded
        #expect(model.visibleEpisodes.map(\.id) == [Sample.episode(2).id])
    }

    @Test func detailOfAnUnsubscribedPodcastIsMissing() async throws {
        let harness = try await Harness.make()
        let model = PodcastDetailViewModel(podcastID: Sample.harborID, library: harness.controller)

        await model.reload()

        #expect(model.isMissing)
    }

    @Test func togglePlayedMarksAndUnmarks() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let model = PodcastDetailViewModel(podcastID: Sample.harborID, library: harness.controller)
        await model.reload()

        await model.togglePlayed(model.episodes[0])
        #expect(model.episodes[0].isFinished)
        #expect(model.detail(for: model.episodes[0]) == "Played")

        await model.togglePlayed(model.episodes[0])
        #expect(!model.episodes[0].isFinished)
    }

    @Test func storageWarningShowsWhenOverTheLimit() async throws {
        let harness = try await Harness.make()
        try await harness.subscribe(Sample.feed(episodes: 1...2))
        try await harness.controller.download(Sample.episode(1).id)
        try await harness.waitForDownloads()
        let model = StorageSettingsViewModel(library: harness.controller)

        await model.select(StorageLimit(bytes: 500))

        #expect(model.limit.bytes == 500)
        #expect(model.warning != nil)
        #expect(model.options.contains(StorageLimit(bytes: 500)))
    }

    @Test func downloadsScreenTogglesPause() async throws {
        let harness = try await Harness.make()
        let model = DownloadsViewModel(library: harness.controller)

        await model.togglePause()
        #expect(model.overview.isPaused)
        #expect(model.pauseButtonTitle == "Resume Downloads")

        await model.togglePause()
        #expect(!model.overview.isPaused)
    }

    @Test func recorderSavesOnlyAfterTheInterval() async throws {
        let harness = try await Harness.make(positionUploadDelay: .seconds(60))
        try await harness.subscribe(Sample.feed(episodes: 1...1))
        let recorder = PlaybackProgressRecorder(library: harness.controller, saveInterval: 15)
        recorder.begin(Sample.episode(1).id, at: 0)

        await recorder.update(10)
        #expect(await harness.controller.status.pendingPositionCount == 0)

        await recorder.update(16)
        #expect(await harness.controller.status.pendingPositionCount == 1)
        #expect(recorder.lastSavedSeconds == 16)
    }
}
