import Foundation

/// The distance hiked in one week or month.
public struct PeriodTotal: Sendable, Equatable {
    /// The first moment of the week or month.
    public let start: Date
    /// In meters.
    public let distance: Double
}

public extension HikeLog {
    /// The distance of each week that has a hike, oldest first.
    func weeklyTotals(calendar: Calendar = .current) -> [PeriodTotal] {
        var distances: [Date: Double] = [:]
        for hike in hikes {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: hike.date) else { continue }
            distances[week.start, default: 0] += hike.distance
        }
        return distances
            .map { PeriodTotal(start: $0.key, distance: $0.value) }
            .sorted { $0.start < $1.start }
    }

    /// The distance of each month that has a hike, oldest first.
    func monthlyTotals(calendar: Calendar = .current) -> [PeriodTotal] {
        var distances: [Date: Double] = [:]
        for hike in hikes {
            guard let month = calendar.dateInterval(of: .month, for: hike.date) else { continue }
            distances[month.start, default: 0] += hike.distance
        }
        return distances
            .map { PeriodTotal(start: $0.key, distance: $0.value) }
            .sorted { $0.start < $1.start }
    }
}
