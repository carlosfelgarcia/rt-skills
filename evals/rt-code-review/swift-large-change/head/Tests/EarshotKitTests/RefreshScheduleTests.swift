import Foundation
import Testing
@testable import EarshotKit

struct RefreshScheduleTests {
    let schedule = RefreshSchedule(interval: 1_800, maxInterval: 86_400)

    private func subscription(lastAttempt: Date?, failures: Int) -> Subscription {
        var subscription = Subscription(
            id: Sample.harborID, feedURL: Sample.harborURL, title: "Harbor Hours",
            author: "", artworkURL: nil, subscribedAt: Sample.start
        )
        subscription.lastAttemptAt = lastAttempt
        subscription.consecutiveFailures = failures
        return subscription
    }

    @Test func neverTriedIsDue() {
        #expect(schedule.isDue(subscription(lastAttempt: nil, failures: 0), at: Sample.start))
    }

    @Test func healthyFeedIsDueAfterTheInterval() {
        let feed = subscription(lastAttempt: Sample.start, failures: 0)
        #expect(!schedule.isDue(feed, at: Sample.start.addingTimeInterval(1_799)))
        #expect(schedule.isDue(feed, at: Sample.start.addingTimeInterval(1_800)))
    }

    @Test(arguments: [(1, 3_600.0), (2, 7_200.0), (5, 57_600.0), (6, 86_400.0), (40, 86_400.0)])
    func failingFeedBacksOff(failures: Int, wait: TimeInterval) {
        #expect(schedule.wait(afterFailures: failures) == wait)
    }

    @Test func intervalHasAFloor() {
        #expect(RefreshSchedule(interval: 1, maxInterval: 0).interval == 60)
        #expect(RefreshSchedule(interval: 1, maxInterval: 0).maxInterval == 60)
    }
}
