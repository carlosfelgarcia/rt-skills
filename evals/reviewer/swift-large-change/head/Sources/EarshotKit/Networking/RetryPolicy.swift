import Foundation

/// How often to send a request again when it fails with a transient error,
/// such as a timeout or a 503.
public struct RetryPolicy: Hashable, Sendable {
    /// The most times the operation runs, the first time included.
    public var maxAttempts: Int
    /// The wait before the second attempt. Each later wait is twice the one
    /// before.
    public var initialDelay: Duration

    public init(maxAttempts: Int, initialDelay: Duration) {
        self.maxAttempts = max(1, maxAttempts)
        self.initialDelay = initialDelay
    }

    public static let standard = RetryPolicy(maxAttempts: 3, initialDelay: .milliseconds(500))
    public static let never = RetryPolicy(maxAttempts: 1, initialDelay: .zero)

    /// Runs `operation` until it succeeds, fails with an error that is not
    /// transient, or has run `maxAttempts` times. Then it returns the result
    /// or throws the last error. Cancellation stops the waits.
    public func run<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
        var attempt = 1
        var delay = initialDelay
        while true {
            do {
                return try await operation()
            } catch where attempt < maxAttempts && Self.isTransient(error) {
                try await Task.sleep(for: delay)
                attempt += 1
                delay *= 2
            }
        }
    }

    public static func isTransient(_ error: any Error) -> Bool {
        switch error {
        case let error as APIError:
            return error.isTransient
        case let error as URLError:
            return URLSessionHTTPClient.offlineCodes.contains(error.code)
        default:
            return false
        }
    }
}
