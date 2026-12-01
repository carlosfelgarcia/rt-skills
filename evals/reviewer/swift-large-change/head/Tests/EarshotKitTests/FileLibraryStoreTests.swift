import Foundation
import Testing
@testable import EarshotKit

struct FileLibraryStoreTests {
    let directory = Sample.temporaryDirectory()
    var store: FileLibraryStore { FileLibraryStore(directory: directory) }

    @Test func missingFileLoadsAsEmpty() throws {
        #expect(try store.load(for: Sample.account.id) == .empty)
    }

    @Test func savedSnapshotLoadsBack() throws {
        var subscription = Subscription(
            id: Sample.harborID, feedURL: Sample.harborURL, title: "Harbor Hours",
            author: "Dockside Audio", artworkURL: nil, subscribedAt: Sample.start
        )
        subscription.etag = "\"v1\""
        let snapshot = LibrarySnapshot(
            subscriptions: [subscription],
            episodes: [Sample.episode(1)],
            queued: [QueuedDownload(episodeID: Sample.episode(1).id, expectedBytes: 1_000, queuedAt: Sample.start)],
            settings: LibrarySettings(storageLimit: .gigabytes(5), deletePlayedDownloads: true)
        )

        try store.save(snapshot, for: Sample.account.id)

        #expect(try store.load(for: Sample.account.id) == snapshot)
    }

    @Test func accountsAreKeptApart() throws {
        try store.save(LibrarySnapshot(episodes: [Sample.episode(1)]), for: Sample.account.id)

        #expect(try store.load(for: Sample.otherAccount.id) == .empty)
    }

    @Test func accountIDCannotLeaveTheDirectory() {
        let folder = store.folder(for: Account.ID("../../etc"))
        #expect(folder.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL)
    }

    @Test func unreadableFileIsSetAsideAndLoadsAsEmpty() throws {
        let url = store.fileURL(for: Sample.account.id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: url)

        #expect(try store.load(for: Sample.account.id) == .empty)
        #expect(FileManager.default.fileExists(atPath: url.appendingPathExtension("unreadable").path))
    }

    @Test func fileFromANewerAppIsNotRead() throws {
        let url = store.fileURL(for: Sample.account.id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"version": 99}"#.utf8).write(to: url)

        #expect(throws: LibraryStoreError.unsupportedVersion(99)) {
            try store.load(for: Sample.account.id)
        }
    }

    @Test func removeAllOfAnUnknownAccountSucceeds() throws {
        try store.removeAll(for: Sample.otherAccount.id)
    }
}
