import Foundation

/// The Earshot server's library API: feeds, subscriptions and playback
/// positions. The server reads each feed for the app, so feeds that are slow
/// or that block mobile clients still load.
public protocol LibraryClient: Sendable {
    /// Reads the feed at `feedURL` through the server. With an `etag` from an
    /// earlier response, the server answers `.notModified` when the feed did
    /// not change.
    func fetchFeed(at feedURL: URL, etag: String?) async throws -> FeedResponse

    /// Records on the server that the account follows the podcast. Calling it
    /// for a podcast the account already follows is not an error.
    func addSubscription(_ podcastID: Podcast.ID) async throws

    /// Records on the server that the account no longer follows the podcast.
    /// Calling it for a podcast the account does not follow is not an error.
    func removeSubscription(_ podcastID: Podcast.ID) async throws

    /// Sends playback positions. The server keeps the newest position of each
    /// episode by `updatedAt`, so sending one twice is not an error.
    func uploadPositions(_ positions: [PlaybackPosition]) async throws
}

/// The server's answer to a feed request.
public enum FeedResponse: Hashable, Sendable {
    /// The feed did not change since the response that sent the given etag.
    case notModified
    case modified(Feed, etag: String?)
}

/// A podcast feed, as the server parsed it.
public struct Feed: Hashable, Sendable {
    /// The server's ID for the podcast. Every feed URL that leads to the same
    /// podcast gets the same ID.
    public var podcastID: Podcast.ID
    public var title: String
    public var author: String
    public var artworkURL: URL?
    /// Newest first.
    public var episodes: [Episode]

    public init(podcastID: Podcast.ID, title: String, author: String, artworkURL: URL?, episodes: [Episode]) {
        self.podcastID = podcastID
        self.title = title
        self.author = author
        self.artworkURL = artworkURL
        self.episodes = episodes
    }
}
