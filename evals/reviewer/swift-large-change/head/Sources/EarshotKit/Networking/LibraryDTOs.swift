import Foundation

// The server's JSON shapes. Keys are snake_case on the wire; the server coders
// of `JSONCoding` convert them.

struct FeedDTO: Decodable {
    var podcastId: String
    var title: String
    var author: String?
    var artworkUrl: URL?
    var episodes: [EpisodeDTO]

    /// The feed, with the episodes that have no usable audio left out. A
    /// feed with no podcast ID is not a feed.
    func feed(requestedURL: URL) throws -> Feed {
        let id = podcastId.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else {
            throw LibraryError.invalidFeed(requestedURL)
        }
        let podcastID = Podcast.ID(id)
        return Feed(
            podcastID: podcastID,
            title: title,
            author: author ?? "",
            artworkURL: artworkUrl,
            episodes: episodes
                .compactMap { $0.episode(podcastID: podcastID) }
                .sorted { $0.publishedAt > $1.publishedAt }
        )
    }
}

struct EpisodeDTO: Decodable {
    var id: String
    var title: String
    var summary: String?
    var publishedAt: Date
    var durationSeconds: Double?
    var audioUrl: URL?
    var audioType: String?
    var audioBytes: Int64?

    /// The episode, or nil when it has no audio file or no ID.
    func episode(podcastID: Podcast.ID) -> Episode? {
        guard let audioUrl, !id.isEmpty else {
            return nil
        }
        let duration = durationSeconds.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0
        let bytes = audioBytes.flatMap { $0 > 0 ? $0 : nil }
        return Episode(
            id: Episode.ID(id),
            podcastID: podcastID,
            title: title,
            summary: summary ?? "",
            publishedAt: publishedAt,
            duration: duration,
            enclosure: .init(url: audioUrl, mimeType: audioType ?? "audio/mpeg", byteCount: bytes)
        )
    }
}

struct SubscriptionRequestDTO: Encodable {
    var podcastId: String
}

struct PositionDTO: Encodable {
    var episodeId: String
    var seconds: Double
    var finished: Bool
    var updatedAt: Date

    init(_ position: PlaybackPosition) {
        episodeId = position.episodeID.rawValue
        seconds = position.seconds
        finished = position.isFinished
        updatedAt = position.updatedAt
    }
}

struct PositionBatchDTO: Encodable {
    var positions: [PositionDTO]
}

struct ErrorDTO: Decodable {
    var code: String
    var message: String?
}
