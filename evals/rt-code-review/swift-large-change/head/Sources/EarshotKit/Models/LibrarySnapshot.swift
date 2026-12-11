import Foundation

/// Everything `LibraryController` keeps for one account between launches.
public struct LibrarySnapshot: Hashable, Sendable, Codable {
    public static let currentVersion = 1

    public var version: Int
    public var subscriptions: [Subscription]
    public var episodes: [Episode]
    public var downloads: [DownloadRecord]
    /// Downloads that were queued or running, in queue order. They start
    /// again from the queue after the next sign-in.
    public var queued: [QueuedDownload]
    public var positions: [PlaybackPosition]
    /// The positions in `positions` that the server has not received yet.
    public var pendingPositionIDs: [Episode.ID]
    public var settings: LibrarySettings

    public init(
        subscriptions: [Subscription] = [],
        episodes: [Episode] = [],
        downloads: [DownloadRecord] = [],
        queued: [QueuedDownload] = [],
        positions: [PlaybackPosition] = [],
        pendingPositionIDs: [Episode.ID] = [],
        settings: LibrarySettings = .standard
    ) {
        self.version = Self.currentVersion
        self.subscriptions = subscriptions
        self.episodes = episodes
        self.downloads = downloads
        self.queued = queued
        self.positions = positions
        self.pendingPositionIDs = pendingPositionIDs
        self.settings = settings
    }

    public static let empty = LibrarySnapshot()
}
