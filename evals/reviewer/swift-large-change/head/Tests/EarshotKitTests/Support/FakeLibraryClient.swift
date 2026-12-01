import Foundation
@testable import EarshotKit

/// A server in memory. Feeds are served with their etag, and a request that
/// sends the current etag gets `.notModified`.
actor FakeLibraryClient: LibraryClient {
    private(set) var feeds: [URL: Feed] = [:]
    private(set) var etags: [URL: String] = [:]
    private(set) var subscribed: Set<Podcast.ID> = []
    private(set) var fetches: [(url: URL, etag: String?)] = []
    private(set) var uploads: [[PlaybackPosition]] = []
    private var fetchErrors: [any Error] = []
    private var uploadErrors: [any Error] = []
    private var etagCounter = 0

    func serve(_ feed: Feed, at url: URL) {
        feeds[url] = feed
        etagCounter += 1
        etags[url] = "\"v\(etagCounter)\""
    }

    /// The next fetches throw these errors, in order, before any feed is served.
    func failNextFetches(with errors: [any Error]) {
        fetchErrors.append(contentsOf: errors)
    }

    func failNextUploads(with errors: [any Error]) {
        uploadErrors.append(contentsOf: errors)
    }

    var fetchCount: Int { fetches.count }
    var uploadedPositions: [PlaybackPosition] { uploads.flatMap { $0 } }

    func fetchFeed(at feedURL: URL, etag: String?) async throws -> FeedResponse {
        fetches.append((feedURL, etag))
        if !fetchErrors.isEmpty {
            throw fetchErrors.removeFirst()
        }
        guard let feed = feeds[feedURL] else {
            throw APIError.status(404)
        }
        if let etag, etag == etags[feedURL] {
            return .notModified
        }
        return .modified(feed, etag: etags[feedURL])
    }

    func addSubscription(_ podcastID: Podcast.ID) async throws {
        subscribed.insert(podcastID)
    }

    func removeSubscription(_ podcastID: Podcast.ID) async throws {
        subscribed.remove(podcastID)
    }

    func uploadPositions(_ positions: [PlaybackPosition]) async throws {
        if !uploadErrors.isEmpty {
            throw uploadErrors.removeFirst()
        }
        uploads.append(positions)
    }
}
