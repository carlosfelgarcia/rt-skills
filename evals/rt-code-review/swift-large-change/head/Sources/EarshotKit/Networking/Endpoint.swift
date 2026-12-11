import Foundation

/// One request to the Earshot server, before the base URL and the token are
/// added.
struct Endpoint: Equatable {
    var method: String
    var path: [String]
    var query: [URLQueryItem] = []
    var headers: [String: String] = [:]
    var body: Data?

    func request(baseURL: URL, token: String) -> URLRequest {
        var url = baseURL
        for component in path {
            url.append(component: component)
        }
        if !query.isEmpty {
            url.append(queryItems: query)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return request
    }
}

extension Endpoint {
    static func feed(_ feedURL: URL, etag: String?) -> Endpoint {
        var endpoint = Endpoint(
            method: "GET",
            path: ["v1", "feeds"],
            query: [URLQueryItem(name: "url", value: feedURL.absoluteString)]
        )
        if let etag {
            endpoint.headers["If-None-Match"] = etag
        }
        return endpoint
    }

    static func addSubscription(_ podcastID: Podcast.ID) throws -> Endpoint {
        Endpoint(
            method: "POST",
            path: ["v1", "subscriptions"],
            body: try JSONCoding.serverEncoder().encode(SubscriptionRequestDTO(podcastId: podcastID.rawValue))
        )
    }

    static func removeSubscription(_ podcastID: Podcast.ID) -> Endpoint {
        Endpoint(method: "DELETE", path: ["v1", "subscriptions", podcastID.rawValue])
    }

    static func uploadPositions(_ positions: [PlaybackPosition]) throws -> Endpoint {
        Endpoint(
            method: "PUT",
            path: ["v1", "positions"],
            body: try JSONCoding.serverEncoder().encode(PositionBatchDTO(positions: positions.map(PositionDTO.init)))
        )
    }
}
