import Foundation

/// A download that can be removed to make room, with when its episode was
/// finished.
public struct EvictionCandidate: Hashable, Sendable {
    public var record: DownloadRecord
    public var finishedAt: Date

    public init(record: DownloadRecord, finishedAt: Date) {
        self.record = record
        self.finishedAt = finishedAt
    }
}

/// Picks which downloads to remove when a new one does not fit under the
/// storage limit. Only episodes the listener finished are candidates: an
/// unplayed or half-played download is never removed to make room.
public enum EvictionPlanner {
    /// The downloads to remove to free at least `bytesNeeded`, the episodes
    /// finished longest ago first. It returns an empty list when nothing needs
    /// to be freed, and nil when all the candidates together are not enough.
    public static func victims(from candidates: [EvictionCandidate], toFree bytesNeeded: Int64) -> [DownloadRecord]? {
        guard bytesNeeded > 0 else {
            return []
        }
        let ordered = candidates.sorted { lhs, rhs in
            if lhs.finishedAt != rhs.finishedAt {
                return lhs.finishedAt < rhs.finishedAt
            }
            if lhs.record.byteCount != rhs.record.byteCount {
                return lhs.record.byteCount > rhs.record.byteCount
            }
            return lhs.record.episodeID.rawValue < rhs.record.episodeID.rawValue
        }
        var freed: Int64 = 0
        var chosen: [DownloadRecord] = []
        for candidate in ordered {
            chosen.append(candidate.record)
            freed += candidate.record.byteCount
            if freed >= bytesNeeded {
                return chosen
            }
        }
        return nil
    }
}
