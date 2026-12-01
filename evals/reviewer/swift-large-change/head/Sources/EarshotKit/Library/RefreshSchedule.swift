import Foundation

/// When a subscription's feed is due for an automatic refresh.
///
/// A feed that refreshes without errors is due `interval` after its last
/// attempt. A failing feed backs off: each failure in a row doubles the wait,
/// up to `maxInterval`, so a dead feed does not cost a request on every
/// launch.
public struct RefreshSchedule: Hashable, Sendable {
    public var interval: TimeInterval
    public var maxInterval: TimeInterval

    public init(interval: TimeInterval = 30 * 60, maxInterval: TimeInterval = 24 * 60 * 60) {
        self.interval = max(60, interval)
        self.maxInterval = max(self.interval, maxInterval)
    }

    public static let standard = RefreshSchedule()

    /// The wait after the last attempt, for a feed with this many failures in
    /// a row.
    public func wait(afterFailures failures: Int) -> TimeInterval {
        guard failures > 0 else {
            return interval
        }
        let factor = pow(2, Double(min(failures, 16)))
        return min(maxInterval, interval * factor)
    }

    /// The time of the next automatic refresh, or nil when it is due now
    /// because the feed was never tried.
    public func nextRefresh(of subscription: Subscription) -> Date? {
        guard let lastAttempt = subscription.lastAttemptAt else {
            return nil
        }
        return lastAttempt.addingTimeInterval(wait(afterFailures: subscription.consecutiveFailures))
    }

    public func isDue(_ subscription: Subscription, at date: Date) -> Bool {
        guard let next = nextRefresh(of: subscription) else {
            return true
        }
        return next <= date
    }
}
