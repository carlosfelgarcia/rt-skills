import TrailLog

final class InMemoryHikeStore: HikeStore {
    struct Full: Error {}

    var saved: [Hike]
    var isFull = false

    init(_ saved: [Hike] = []) {
        self.saved = saved
    }

    func load() -> [Hike] {
        saved
    }

    func save(_ hikes: [Hike]) throws {
        if isFull { throw Full() }
        saved = hikes
    }
}
