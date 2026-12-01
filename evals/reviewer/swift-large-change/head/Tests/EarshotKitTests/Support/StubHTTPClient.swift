import Foundation
import Synchronization
@testable import EarshotKit

/// Answers each request with the next queued response, and records the
/// requests.
final class StubHTTPClient: HTTPClient {
    struct Response {
        var status: Int
        var body: Data = Data()
        var headers: [String: String] = [:]
    }

    private let state = Mutex<(responses: [Response], requests: [URLRequest])>(([], []))

    func enqueue(_ response: Response) {
        state.withLock { $0.responses.append(response) }
    }

    func enqueue(status: Int, json: String, headers: [String: String] = [:]) {
        enqueue(Response(status: status, body: Data(json.utf8), headers: headers))
    }

    var requests: [URLRequest] { state.withLock { $0.requests } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let next: Response? = state.withLock {
            $0.requests.append(request)
            return $0.responses.isEmpty ? nil : $0.responses.removeFirst()
        }
        guard let next else {
            throw APIError.offline
        }
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: next.status,
            httpVersion: "HTTP/1.1",
            headerFields: next.headers
        )!
        return (next.body, response)
    }
}
