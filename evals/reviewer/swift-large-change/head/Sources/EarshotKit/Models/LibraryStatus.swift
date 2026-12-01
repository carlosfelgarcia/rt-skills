import Foundation

/// A summary of the library that observers receive after each change.
public struct LibraryStatus: Hashable, Sendable {
    public var accountID: Account.ID?
    public var subscriptionCount: Int
    public var refreshingCount: Int
    public var queuedCount: Int
    public var downloadingCount: Int
    public var failedDownloadCount: Int
    public var usedBytes: Int64
    public var reservedBytes: Int64
    public var limitBytes: Int64
    public var isPaused: Bool
    public var pendingPositionCount: Int
    /// The last error from saving the library, until a save succeeds.
    public var persistenceError: String?

    public var isSignedIn: Bool { accountID != nil }

    public static let signedOut = LibraryStatus(
        accountID: nil, subscriptionCount: 0, refreshingCount: 0, queuedCount: 0,
        downloadingCount: 0, failedDownloadCount: 0, usedBytes: 0, reservedBytes: 0,
        limitBytes: StorageLimit.standard.bytes, isPaused: false, pendingPositionCount: 0,
        persistenceError: nil
    )
}

/// Where an episode's download stands.
public enum DownloadState: Hashable, Sendable {
    case notDownloaded
    case queued
    case downloading
    case downloaded
    case failed(DownloadFailure.Reason)
}

/// One row of a podcast's episode list.
public struct EpisodeSummary: Identifiable, Hashable, Sendable {
    public var id: Episode.ID
    public var podcastID: Podcast.ID
    public var title: String
    public var publishedAt: Date
    public var duration: TimeInterval
    public var position: PlaybackPosition?
    public var downloadState: DownloadState

    public var isFinished: Bool { position?.isFinished ?? false }
}

/// One row of the library's podcast list.
public struct SubscriptionSummary: Identifiable, Hashable, Sendable {
    public var id: Podcast.ID
    public var title: String
    public var author: String
    public var artworkURL: URL?
    public var episodeCount: Int
    public var unplayedCount: Int
    public var autoDownload: Bool
    public var isRefreshing: Bool
    public var lastRefreshedAt: Date?
    public var lastError: RefreshFailure?
}

/// The downloads screen's content.
public struct DownloadOverview: Hashable, Sendable {
    public var downloading: [EpisodeSummary]
    public var queued: [EpisodeSummary]
    public var failed: [EpisodeSummary]
    public var downloaded: [EpisodeSummary]
    public var usedBytes: Int64
    public var limitBytes: Int64
    public var isPaused: Bool

    public static let empty = DownloadOverview(
        downloading: [], queued: [], failed: [], downloaded: [],
        usedBytes: 0, limitBytes: StorageLimit.standard.bytes, isPaused: false
    )
}
