import Foundation
import Synchronization
import Testing
@testable import EarshotKit

enum Sample {
    static let account = Account(id: Account.ID("acct-1"), displayName: "Ana")
    static let otherAccount = Account(id: Account.ID("acct-2"), displayName: "Ben")
    static let start = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01T00:00:00Z

    static let harborURL = URL(string: "https://feeds.example.com/harbor.xml")!
    static let harborID = Podcast.ID("pod-harbor")
    static let ridgeURL = URL(string: "https://feeds.example.com/ridge.xml")!
    static let ridgeID = Podcast.ID("pod-ridge")

    static func episode(_ number: Int, of podcastID: Podcast.ID = harborID, bytes: Int64? = 1_000, duration: TimeInterval = 1_800) -> Episode {
        Episode(
            id: Episode.ID("\(podcastID.rawValue)-ep\(number)"),
            podcastID: podcastID,
            title: "Episode \(number)",
            summary: "Notes for episode \(number).",
            publishedAt: start.addingTimeInterval(Double(number) * 86_400),
            duration: duration,
            enclosure: .init(
                url: URL(string: "https://cdn.example.com/\(podcastID.rawValue)/\(number).mp3")!,
                mimeType: "audio/mpeg",
                byteCount: bytes
            )
        )
    }

    static func feed(_ podcastID: Podcast.ID = harborID, title: String = "Harbor Hours", episodes numbers: ClosedRange<Int>, bytes: Int64? = 1_000) -> Feed {
        Feed(
            podcastID: podcastID,
            title: title,
            author: "Dockside Audio",
            artworkURL: nil,
            episodes: numbers.reversed().map { episode($0, of: podcastID, bytes: bytes) }
        )
    }

    static func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appending(component: "earshot-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }
}

/// A test clock that only moves when told to.
final class TestClock: Sendable {
    private let state: Mutex<Date>

    init(_ start: Date = Sample.start) {
        state = Mutex(start)
    }

    var now: Date { state.withLock { $0 } }

    func advance(by seconds: TimeInterval) {
        state.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

/// A controller wired to fakes, signed in to `Sample.account`.
struct Harness {
    let controller: LibraryController
    let client: FakeLibraryClient
    let downloader: FakeEpisodeDownloader
    let store: InMemoryLibraryStore
    let files: DownloadFiles
    let clock: TestClock

    static func make(
        store: InMemoryLibraryStore = InMemoryLibraryStore(),
        limit: StorageLimit? = nil,
        maxConcurrentDownloads: Int = 2,
        positionUploadDelay: Duration = .zero,
        signIn: Bool = true
    ) async throws -> Harness {
        let root = Sample.temporaryDirectory()
        let client = FakeLibraryClient()
        let downloader = FakeEpisodeDownloader(directory: root.appending(component: "staging"))
        let files = DownloadFiles(directory: root.appending(component: "downloads"))
        let clock = TestClock()
        let controller = LibraryController(
            client: client,
            downloader: downloader,
            store: store,
            files: files,
            retry: .never,
            maxConcurrentDownloads: maxConcurrentDownloads,
            positionUploadDelay: positionUploadDelay,
            now: { clock.now }
        )
        if signIn {
            try await controller.signIn(Sample.account)
        }
        if let limit {
            await controller.setStorageLimit(limit)
        }
        return Harness(controller: controller, client: client, downloader: downloader, store: store, files: files, clock: clock)
    }

    /// Serves `feed` and subscribes to it.
    @discardableResult
    func subscribe(_ feed: Feed, at url: URL = Sample.harborURL) async throws -> Podcast.ID {
        await client.serve(feed, at: url)
        return try await controller.subscribe(to: url)
    }

    /// Waits until no download is queued or running.
    func waitForDownloads() async throws {
        try await waitUntil { status in status.queuedCount == 0 && status.downloadingCount == 0 }
    }

    func waitUntil(_ condition: @escaping (LibraryStatus) -> Bool) async throws {
        for _ in 0..<400 {
            if condition(await controller.status) {
                return
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Timed out waiting for the library")
    }
}
