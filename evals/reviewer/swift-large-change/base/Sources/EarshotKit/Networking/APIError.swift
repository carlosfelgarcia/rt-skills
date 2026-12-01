import Foundation

/// A failed call to the Earshot server.
public enum APIError: Error, Equatable, Sendable {
    /// The response was not an HTTP response.
    case invalidResponse
    /// The server answered with a status code the call does not expect.
    case status(Int)
    /// The body did not decode. The associated value names the type.
    case decoding(String)
}
