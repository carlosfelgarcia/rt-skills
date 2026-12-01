import Foundation

/// An episode's audio file that is stored on the device.
public struct DownloadRecord: Hashable, Sendable, Codable {
    public var episodeID: Episode.ID
    public var podcastID: Podcast.ID
    /// The file's name in the downloads folder of `DownloadFiles`.
    public var fileName: String
    public var byteCount: Int64
    public var downloadedAt: Date

    public init(episodeID: Episode.ID, podcastID: Podcast.ID, fileName: String, byteCount: Int64, downloadedAt: Date) {
        self.episodeID = episodeID
        self.podcastID = podcastID
        self.fileName = fileName
        self.byteCount = byteCount
        self.downloadedAt = downloadedAt
    }
}

/// An episode that waits for a download slot, with the space held for it.
public struct QueuedDownload: Hashable, Sendable, Codable {
    public var episodeID: Episode.ID
    /// The bytes held against the storage limit until the download ends.
    public var expectedBytes: Int64
    public var queuedAt: Date

    public init(episodeID: Episode.ID, expectedBytes: Int64, queuedAt: Date) {
        self.episodeID = episodeID
        self.expectedBytes = expectedBytes
        self.queuedAt = queuedAt
    }
}

/// Why the last download of an episode failed, in the terms the user sees.
public struct DownloadFailure: Hashable, Sendable {
    public enum Reason: String, Hashable, Sendable {
        case offline
        case storageFull
        case fileChanged
        case server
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
        case DownloadError.interrupted:
            reason = .offline
        case DownloadError.resumeRejected:
            reason = .fileChanged
        case DownloadError.httpStatus, APIError.status:
            reason = .server
        case DownloadError.notEnoughSpace, LibraryError.storageFull:
            reason = .storageFull
        case APIError.offline:
            reason = .offline
        default:
            reason = .other
        }
    }
}
