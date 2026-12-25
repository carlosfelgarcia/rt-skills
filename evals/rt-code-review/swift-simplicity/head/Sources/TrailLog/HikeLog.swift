import Foundation
import Observation

/// The hikes of one person, newest first, with their totals.
@Observable
public final class HikeLog {
    public private(set) var hikes: [Hike] = []
    public private(set) var hikeCount = 0
    /// In meters.
    public private(set) var totalDistance = 0.0

    private let store: any HikeStore
    private let sorter = HikeSorterFactory.makeSorter()

    public init(store: any HikeStore) throws {
        self.store = store
        hikes = sorter.sorted(try store.load())
        hikeCount = hikes.count
        totalDistance = hikes.reduce(0) { $0 + $1.distance }
    }

    /// Adds `hike`, or replaces the hike with the same ID.
    public func save(_ hike: Hike) throws {
        let updated = sorter.sorted(hikes.filter { $0.id != hike.id } + [hike])
        try store.save(updated)
        hikes = updated
        hikeCount = updated.count
        totalDistance = updated.reduce(0) { $0 + $1.distance }
    }

    public func delete(_ id: Hike.ID) throws {
        let updated = hikes.filter { $0.id != id }
        try store.save(updated)
        hikes = updated
        hikeCount = updated.count
        totalDistance = updated.reduce(0) { $0 + $1.distance }
    }

    /// The hikes from `start` up to `end`, at most `limit` of them.
    public func hikes(from start: Date, to end: Date, limit: Int? = nil) -> [Hike] {
        let matches = hikes.filter { $0.date >= start && $0.date < end }
        guard let limit else { return matches }
        return Array(matches.prefix(limit))
    }
}
