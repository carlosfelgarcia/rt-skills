import Foundation
import OSLog

/// `LibraryClient` over HTTPS, with JSON bodies.
public struct HTTPLibraryClient: LibraryClient {
    private let baseURL: URL
    private let http: any HTTPClient
    private let token: @Sendable () async throws -> String
    private let logger = Logger(subsystem: "app.earshot", category: "api")

    /// - Parameters:
    ///   - baseURL: The server root, such as `https://api.earshot.example`.
    ///   - http: Sends the requests.
    ///   - token: Returns the account's current access token. It is called
    ///     once per request, so it can refresh the token when it expires.
    public init(
        baseURL: URL,
        http: any HTTPClient = URLSessionHTTPClient(),
        token: @escaping @Sendable () async throws -> String
    ) {
        self.baseURL = baseURL
        self.http = http
        self.token = token
    }

    public func fetchFeed(at feedURL: URL, etag: String?) async throws -> FeedResponse {
        let (data, response) = try await send(.feed(feedURL, etag: etag))
        switch response.statusCode {
        case 304:
            return .notModified
        case 200:
            let dto = try decode(FeedDTO.self, from: data)
            let feed = try dto.feed(requestedURL: feedURL)
            return .modified(feed, etag: response.value(forHTTPHeaderField: "ETag"))
        default:
            throw failure(for: response, data: data)
        }
    }

    public func addSubscription(_ podcastID: Podcast.ID) async throws {
        let (data, response) = try await send(try .addSubscription(podcastID))
        guard response.statusCode == 200 || response.statusCode == 201 else {
            throw failure(for: response, data: data)
        }
    }

    public func removeSubscription(_ podcastID: Podcast.ID) async throws {
        let (data, response) = try await send(.removeSubscription(podcastID))
        // 404: the account did not follow it, which is the state we want.
        guard response.statusCode == 204 || response.statusCode == 404 else {
            throw failure(for: response, data: data)
        }
    }

    public func uploadPositions(_ positions: [PlaybackPosition]) async throws {
        guard !positions.isEmpty else {
            return
        }
        for chunk in positions.chunked(into: Self.positionsPerRequest) {
            let (data, response) = try await send(try .uploadPositions(Array(chunk)))
            guard response.statusCode == 204 else {
                throw failure(for: response, data: data)
            }
        }
    }

    /// The server takes at most this many positions in one request.
    static let positionsPerRequest = 100

    private func send(_ endpoint: Endpoint) async throws -> (Data, HTTPURLResponse) {
        let request = endpoint.request(baseURL: baseURL, token: try await token())
        let (data, response) = try await http.send(request)
        if response.statusCode == 401 {
            throw APIError.unauthorized
        }
        return (data, response)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONCoding.serverDecoder().decode(type, from: data)
        } catch {
            logger.error("Could not decode \(String(describing: type)): \(String(describing: error))")
            throw APIError.decoding(String(describing: type))
        }
    }

    private func failure(for response: HTTPURLResponse, data: Data) -> APIError {
        if let body = try? JSONCoding.serverDecoder().decode(ErrorDTO.self, from: data) {
            logger.notice("Server error \(response.statusCode): \(body.code)")
        }
        return .status(response.statusCode)
    }
}

extension Array {
    /// The array cut into runs of at most `size` elements, in order.
    func chunked(into size: Int) -> [ArraySlice<Element>] {
        precondition(size > 0, "chunk size must be positive")
        return stride(from: 0, to: count, by: size).map { start in
            self[start..<Swift.min(start + size, count)]
        }
    }
}
