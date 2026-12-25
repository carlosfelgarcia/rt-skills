/// Puts hikes in the order the log shows them.
protocol HikeSorting {
    func sorted(_ hikes: [Hike]) -> [Hike]
}

/// Sorts hikes by date, the newest first.
struct NewestFirstHikeSorter: HikeSorting {
    func sorted(_ hikes: [Hike]) -> [Hike] {
        hikes.sorted { $0.date > $1.date }
    }
}

/// Makes the sorter for the log.
enum HikeSorterFactory {
    static func makeSorter() -> any HikeSorting {
        NewestFirstHikeSorter()
    }
}
