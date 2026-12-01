import Foundation

/// A failed call to the Earshot server.
public enum APIError: Error, Equatable, Sendable {
    /// The response was not an HTTP response.
    case invalidResponse
    /// The server answered with a status code the call does not expect.
    case status(Int)
    /// The body did not decode. The associated value names the type.
    case decoding(String)
    /// The server did not accept the account's token.
    case unauthorized
    /// The device has no connection, or lost it during the call.
    case offline

    /// True when the same call can succeed if it is sent again later.
    public var isTransient: Bool {
        switch self {
        case .offline:
            return true
        case .status(let code):
            return code == 408 || code == 429 || (500...599).contains(code)
        case .invalidResponse, .decoding, .unauthorized:
            return false
        }
    }
}
