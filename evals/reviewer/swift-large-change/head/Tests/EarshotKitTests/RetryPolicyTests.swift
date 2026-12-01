import Foundation
import Synchronization
import Testing
@testable import EarshotKit

struct RetryPolicyTests {
    private final class Counter: Sendable {
        let value = Mutex(0)
        func next() -> Int { value.withLock { $0 += 1; return $0 } }
    }

    @Test func transientErrorsAreRetried() async throws {
        let counter = Counter()
        let policy = RetryPolicy(maxAttempts: 3, initialDelay: .milliseconds(1))

        let result = try await policy.run {
            if counter.next() < 3 { throw APIError.status(503) }
            return "ok"
        }

        #expect(result == "ok")
        #expect(counter.value.withLock { $0 } == 3)
    }

    @Test func otherErrorsAreNotRetried() async throws {
        let counter = Counter()
        let policy = RetryPolicy(maxAttempts: 3, initialDelay: .milliseconds(1))

        await #expect(throws: APIError.unauthorized) {
            try await policy.run { () -> Int in
                _ = counter.next()
                throw APIError.unauthorized
            }
        }
        #expect(counter.value.withLock { $0 } == 1)
    }

    @Test func lastErrorIsThrownAfterTheLastAttempt() async throws {
        let counter = Counter()
        let policy = RetryPolicy(maxAttempts: 2, initialDelay: .milliseconds(1))

        await #expect(throws: APIError.offline) {
            try await policy.run { () -> Int in
                _ = counter.next()
                throw APIError.offline
            }
        }
        #expect(counter.value.withLock { $0 } == 2)
    }

    @Test(arguments: [(APIError.status(429), true), (.status(500), true), (.status(404), false), (.decoding("X"), false)])
    func transientStatuses(error: APIError, transient: Bool) {
        #expect(error.isTransient == transient)
    }
}
