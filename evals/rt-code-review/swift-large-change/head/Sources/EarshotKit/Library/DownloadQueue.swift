import Foundation

/// The downloads that wait for a slot, in the order they start. An episode is
/// in the queue at most once.
public struct DownloadQueue: Hashable, Sendable {
    public private(set) var items: [QueuedDownload]

    public init(_ items: [QueuedDownload] = []) {
        var seen: Set<Episode.ID> = []
        self.items = items.filter { seen.insert($0.episodeID).inserted }
    }

    public var count: Int { items.count }
    public var isEmpty: Bool { items.isEmpty }

    /// The bytes that the queued downloads hold against the storage limit.
    public var totalExpectedBytes: Int64 {
        items.reduce(0) { $0 + $1.expectedBytes }
    }

    public func contains(_ episodeID: Episode.ID) -> Bool {
        items.contains { $0.episodeID == episodeID }
    }

    /// Adds `item` at the end. When its episode is already queued, the queue
    /// does not change.
    public mutating func append(_ item: QueuedDownload) {
        guard !contains(item.episodeID) else {
            return
        }
        items.append(item)
    }

    /// Puts `item` first, so it starts before every other queued download.
    /// When its episode is already queued, that entry moves to the front.
    public mutating func pushFront(_ item: QueuedDownload) {
        items.removeAll { $0.episodeID == item.episodeID }
        items.insert(item, at: 0)
    }

    public mutating func popFirst() -> QueuedDownload? {
        items.isEmpty ? nil : items.removeFirst()
    }

    /// Removes the episode's entry and returns it, or returns nil when the
    /// episode is not queued.
    @discardableResult
    public mutating func remove(_ episodeID: Episode.ID) -> QueuedDownload? {
        guard let index = items.firstIndex(where: { $0.episodeID == episodeID }) else {
            return nil
        }
        return items.remove(at: index)
    }

    /// Moves the episode's entry to the front. It returns false when the
    /// episode is not queued.
    @discardableResult
    public mutating func moveToFront(_ episodeID: Episode.ID) -> Bool {
        guard let item = remove(episodeID) else {
            return false
        }
        items.insert(item, at: 0)
        return true
    }
}
