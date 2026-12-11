import Foundation

/// A podcast the account follows, with what the library knows about its feed.
public struct Subscription: Identifiable, Hashable, Sendable, Codable {
    public var id: Podcast.ID
    public var feedURL: URL
    public var title: String
    public var author: String
    public var artworkURL: URL?
    public var subscribedAt: Date
    /// Download each new episode that a refresh finds.
    public var autoDownload: Bool
    /// The feed's entity tag from the last full response, sent back so the
    /// server can answer 304 when nothing changed.
    public var etag: String?
    /// The start of the last refresh, whatever its result.
    public var lastAttemptAt: Date?
    /// The end of the last refresh that succeeded.
    public var lastRefreshedAt: Date?
    /// Failed refreshes since the last one that succeeded.
    public var consecutiveFailures: Int
    /// Why the last refresh failed, while the feed is failing.
    public var lastError: RefreshFailure?

    public init(
        id: Podcast.ID,
        feedURL: URL,
        title: String,
        author: String,
        artworkURL: URL?,
        subscribedAt: Date,
        autoDownload: Bool = false
    ) {
        self.id = id
        self.feedURL = feedURL
        self.title = title
        self.author = author
        self.artworkURL = artworkURL
        self.subscribedAt = subscribedAt
        self.autoDownload = autoDownload
        self.etag = nil
        self.lastAttemptAt = nil
        self.lastRefreshedAt = nil
        self.consecutiveFailures = 0
        self.lastError = nil
    }

    public var podcast: Podcast {
        Podcast(id: id, title: title, author: author, artworkURL: artworkURL, feedURL: feedURL)
    }
}

/// Why a feed refresh failed, in the terms the user sees.
public struct RefreshFailure: Hashable, Sendable, Codable {
    public enum Reason: String, Hashable, Sendable, Codable {
        case offline
        case feedNotFound
        case server
        case invalidFeed
        case other
    }

    public var reason: Reason
    public var occurredAt: Date

    public init(reason: Reason, occurredAt: Date) {
        self.reason = reason
        self.occurredAt = occurredAt
    }

    public init(_ error: any Error, at date: Date) {
        self.occurredAt = date
        switch error {
        case let error as APIError:
            switch error {
            case .offline: reason = .offline
            case .status(404), .status(410): reason = .feedNotFound
            case .status, .unauthorized, .invalidResponse: reason = .server
            case .decoding: reason = .invalidFeed
            }
        case is LibraryError:
            reason = .invalidFeed
        default:
            reason = .other
        }
    }
}
