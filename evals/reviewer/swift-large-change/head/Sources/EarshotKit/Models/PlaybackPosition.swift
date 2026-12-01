import Foundation

/// Where the listener is in an episode. The newest `updatedAt` wins when two
/// devices disagree.
public struct PlaybackPosition: Hashable, Sendable, Codable {
    public var episodeID: Episode.ID
    public var seconds: TimeInterval
    public var isFinished: Bool
    public var updatedAt: Date

    public init(episodeID: Episode.ID, seconds: TimeInterval, isFinished: Bool, updatedAt: Date) {
        self.episodeID = episodeID
        self.seconds = seconds
        self.isFinished = isFinished
        self.updatedAt = updatedAt
    }

    /// The share of `duration` played, from 0 to 1. A finished episode is 1,
    /// and an episode with no known duration is 0 until it finishes.
    public func progress(of duration: TimeInterval) -> Double {
        if isFinished {
            return 1
        }
        guard duration > 0 else {
            return 0
        }
        return min(1, max(0, seconds / duration))
    }

    /// The seconds left to play, or nil when the duration is unknown.
    public func remaining(of duration: TimeInterval) -> TimeInterval? {
        guard duration > 0 else {
            return nil
        }
        return isFinished ? 0 : max(0, duration - seconds)
    }
}
