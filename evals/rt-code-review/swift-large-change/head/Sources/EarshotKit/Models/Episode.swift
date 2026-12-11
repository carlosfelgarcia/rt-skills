import Foundation

/// One episode of a podcast, with the audio file that plays it.
public struct Episode: Identifiable, Hashable, Sendable, Codable {
    public typealias ID = Identifier<Episode>

    /// The audio file of an episode.
    public struct Enclosure: Hashable, Sendable, Codable {
        public var url: URL
        public var mimeType: String
        /// The size the feed gives for the file, or nil when it gives none.
        /// Many feeds write 0 or a wrong value, so treat it as an estimate.
        public var byteCount: Int64?

        public init(url: URL, mimeType: String, byteCount: Int64? = nil) {
            self.url = url
            self.mimeType = mimeType
            self.byteCount = byteCount
        }

        /// The file extension to store the audio under, from the URL or else
        /// from the MIME type.
        public var fileExtension: String {
            let fromURL = url.pathExtension.lowercased()
            if !fromURL.isEmpty, fromURL.count <= 4 {
                return fromURL
            }
            switch mimeType.lowercased() {
            case "audio/mp4", "audio/x-m4a", "audio/m4a": return "m4a"
            case "audio/aac": return "aac"
            case "audio/ogg", "audio/opus": return "ogg"
            default: return "mp3"
            }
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
