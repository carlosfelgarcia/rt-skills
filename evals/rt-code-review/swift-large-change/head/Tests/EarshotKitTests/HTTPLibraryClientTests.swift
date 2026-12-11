import Foundation
import Testing
@testable import EarshotKit

struct HTTPLibraryClientTests {
    let http = StubHTTPClient()
    var client: HTTPLibraryClient {
        HTTPLibraryClient(baseURL: URL(string: "https://api.earshot.example")!, http: http, token: { "token-1" })
    }

    static let feedJSON = """
    {
      "podcast_id": "pod-harbor",
      "title": "Harbor Hours",
      "author": "Dockside Audio",
      "episodes": [
        {"id": "e1", "title": "One", "published_at": "2026-01-02T08:00:00Z", "duration_seconds": 1800,
         "audio_url": "https://cdn.example.com/1.mp3", "audio_type": "audio/mpeg", "audio_bytes": 28000000},
        {"id": "e2", "title": "Two", "published_at": "2026-01-09T08:00:00Z", "duration_seconds": 0,
         "audio_url": "https://cdn.example.com/2.m4a", "audio_bytes": 0},
        {"id": "e3", "title": "Trailer with no audio", "published_at": "2026-01-01T08:00:00Z"}
      ]
    }
    """

    @Test func fetchFeedDecodesEpisodesNewestFirst() async throws {
        http.enqueue(status: 200, json: Self.feedJSON, headers: ["ETag": "\"abc\""])

        let response = try await client.fetchFeed(at: Sample.harborURL, etag: nil)

        guard case .modified(let feed, let etag) = response else {
            Issue.record("Expected a full feed")
            return
        }
        #expect(etag == "\"abc\"")
        #expect(feed.podcastID == Podcast.ID("pod-harbor"))
        #expect(feed.episodes.map(\.id.rawValue) == ["e2", "e1"])
        #expect(feed.episodes[0].duration == 0)
        #expect(feed.episodes[0].enclosure.byteCount == nil)
        #expect(feed.episodes[1].enclosure.byteCount == 28_000_000)
    }

    @Test func fetchFeedSendsTheEtagAndTheToken() async throws {
        http.enqueue(status: 304, json: "")

        let response = try await client.fetchFeed(at: Sample.harborURL, etag: "\"abc\"")

        #expect(response == .notModified)
        let request = try #require(http.requests.first)
        #expect(request.value(forHTTPHeaderField: "If-None-Match") == "\"abc\"")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.url?.absoluteString == "https://api.earshot.example/v1/feeds?url=https://feeds.example.com/harbor.xml")
    }

    @Test func feedWithNoPodcastIDIsInvalid() async throws {
        http.enqueue(status: 200, json: #"{"podcast_id": " ", "title": "X", "episodes": []}"#)

        await #expect(throws: LibraryError.invalidFeed(Sample.harborURL)) {
            try await client.fetchFeed(at: Sample.harborURL, etag: nil)
        }
    }

    @Test func undecodableBodyIsADecodingError() async throws {
        http.enqueue(status: 200, json: "<rss></rss>")

        await #expect(throws: APIError.decoding("FeedDTO")) {
            try await client.fetchFeed(at: Sample.harborURL, etag: nil)
        }
    }

    @Test func unauthorizedIsReportedAsSuch() async throws {
        http.enqueue(status: 401, json: "{}")

        await #expect(throws: APIError.unauthorized) {
            try await client.addSubscription(Sample.harborID)
        }
    }

    @Test func removingASubscriptionThatIsGoneSucceeds() async throws {
        http.enqueue(status: 404, json: #"{"code": "not_subscribed"}"#)

        try await client.removeSubscription(Sample.harborID)

        let request = try #require(http.requests.first)
        #expect(request.httpMethod == "DELETE")
        #expect(request.url?.path() == "/v1/subscriptions/pod-harbor")
    }

    @Test func positionsAreSentInChunks() async throws {
        let positions = (0..<250).map { index in
            PlaybackPosition(episodeID: Episode.ID("e\(index)"), seconds: Double(index), isFinished: false, updatedAt: Sample.start)
        }
        for _ in 0..<3 {
            http.enqueue(status: 204, json: "")
        }

        try await client.uploadPositions(positions)

        #expect(http.requests.count == 3)
        let body = try #require(http.requests.first?.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect((json["positions"] as? [Any])?.count == 100)
    }

    @Test func noPositionsSendsNothing() async throws {
        try await client.uploadPositions([])
        #expect(http.requests.isEmpty)
    }

    @Test func serverErrorKeepsItsStatus() async throws {
        http.enqueue(status: 503, json: #"{"code": "maintenance"}"#)

        await #expect(throws: APIError.status(503)) {
            try await client.uploadPositions([
                PlaybackPosition(episodeID: Episode.ID("e1"), seconds: 1, isFinished: false, updatedAt: Sample.start),
            ])
        }
    }
}
