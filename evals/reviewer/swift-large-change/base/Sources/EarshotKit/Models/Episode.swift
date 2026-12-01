import Foundation

/// One episode of a podcast, with the audio file that plays it.
public struct Episode: Identifiable, Hashable, Sendable, Codable {
    public typealias ID = Identifier<Episode>

    /// The audio file of an episode.
    public struct Enclosure: Hashable, Sendable, Codable {
        public var url: URL
        public var mimeType: String

        public init(url: URL, mimeType: String) {
            self.url = url
            self.mimeType = mimeType
        }
    }

    public var id: ID
    public var podcastID: Podcast.ID
    public var title: String
    public var summary: String
    public var publishedAt: Date
    /// The length in seconds, or 0 when the feed does not say.
    public var duration: TimeInterval
    public var enclosure: Enclosure

    public init(
        id: ID,
        podcastID: Podcast.ID,
        title: String,
        summary: String,
        publishedAt: Date,
        duration: TimeInterval,
        enclosure: Enclosure
    ) {
        self.id = id
        self.podcastID = podcastID
        self.title = title
        self.summary = summary
        self.publishedAt = publishedAt
        self.duration = duration
        self.enclosure = enclosure
    }
}
