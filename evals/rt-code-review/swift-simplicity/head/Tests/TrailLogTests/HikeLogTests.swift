import Foundation
import Testing
@testable import TrailLog

struct HikeLogTests {
    private let day = 86_400.0

    private func hike(_ name: String, day number: Double, meters: Double = 1_000) -> Hike {
        Hike(name: name, date: Date(timeIntervalSince1970: number * day), distance: meters, duration: 600)
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test func loadsTheStoredHikesNewestFirst() throws {
        let log = try HikeLog(store: InMemoryHikeStore([hike("Old", day: 1, meters: 2_000), hike("New", day: 2)]))
        #expect(log.hikes.map(\.name) == ["New", "Old"])
        #expect(log.hikeCount == 2)
        #expect(log.totalDistance == 3_000)
    }

    @Test func savingAHikeAgainReplacesIt() throws {
        let store = InMemoryHikeStore()
        let log = try HikeLog(store: store)
        var ridge = hike("Ridge", day: 1)
        try log.save(ridge)
        ridge.distance = 4_000
        try log.save(ridge)
        #expect(log.hikeCount == 1)
        #expect(log.totalDistance == 4_000)
        #expect(store.saved == [ridge])
    }

    @Test func deletingAHikeTakesItOutOfTheTotals() throws {
        let ridge = hike("Ridge", day: 1)
        let log = try HikeLog(store: InMemoryHikeStore([ridge, hike("Lake", day: 2, meters: 500)]))
        try log.delete(ridge.id)
        #expect(log.hikes.map(\.name) == ["Lake"])
        #expect(log.hikeCount == 1)
        #expect(log.totalDistance == 500)
    }

    @Test func aFailedSaveLeavesTheLogAsItWas() throws {
        let store = InMemoryHikeStore([hike("Ridge", day: 1)])
        let log = try HikeLog(store: store)
        store.isFull = true
        #expect(throws: InMemoryHikeStore.Full.self) { try log.save(hike("Lake", day: 2)) }
        #expect(log.hikes.map(\.name) == ["Ridge"])
        #expect(log.totalDistance == 1_000)
    }

    @Test func findsTheHikesOfAPeriod() throws {
        let log = try HikeLog(store: InMemoryHikeStore((1...4).map { hike("Day \($0)", day: Double($0)) }))
        let start = Date(timeIntervalSince1970: 2 * day)
        let end = Date(timeIntervalSince1970: 4 * day)
        #expect(log.hikes(from: start, to: end).map(\.name) == ["Day 3", "Day 2"])
        #expect(log.hikes(from: start, to: end, limit: 1).map(\.name) == ["Day 3"])
    }

    @Test func addsUpEachWeekAndMonth() throws {
        // Day 4 is Monday 5 January 1970, and day 31 is 1 February.
        let log = try HikeLog(store: InMemoryHikeStore([
            hike("A", day: 4), hike("B", day: 10, meters: 500), hike("C", day: 31, meters: 700),
        ]))
        #expect(log.weeklyTotals(calendar: utc) == [
            PeriodTotal(start: Date(timeIntervalSince1970: 4 * day), distance: 1_500),
            PeriodTotal(start: Date(timeIntervalSince1970: 25 * day), distance: 700),
        ])
        #expect(log.monthlyTotals(calendar: utc) == [
            PeriodTotal(start: Date(timeIntervalSince1970: 0), distance: 1_500),
            PeriodTotal(start: Date(timeIntervalSince1970: 31 * day), distance: 700),
        ])
    }
}
