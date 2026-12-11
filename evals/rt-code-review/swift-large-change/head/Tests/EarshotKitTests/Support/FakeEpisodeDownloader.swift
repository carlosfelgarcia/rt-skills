import Foundation
@testable import EarshotKit

/// Writes a small file for each request. A URL can be held, so that its
/// download waits until the test releases it, or set to fail.
actor FakeEpisodeDownloader: EpisodeDownloader {
    private let directory: URL
    private(set) var requests: [DownloadRequest] = []
    private var sizes: [URL: Int64] = [:]
    private var errors: [URL: [any Error]] = [:]
    private var held: Set<URL> = []
    private var waiting: [URL: [CheckedContinuation<Void, Never>]] = [:]

    init(directory: URL) {
        self.directory = directory
    }

    func setSize(_ bytes: Int64, for url: URL) {
        sizes[url] = bytes
    }

    func failNext(_ url: URL, with errors: [any Error]) {
        self.errors[url, default: []].append(contentsOf: errors)
    }

    func hold(_ url: URL) {
        held.insert(url)
    }

    func release(_ url: URL) {
        held.remove(url)
        for continuation in waiting.removeValue(forKey: url) ?? [] {
            continuation.resume()
        }
    }

    func requestCount(for url: URL) -> Int {
        requests.filter { $0.url == url }.count
    }

    func download(_ request: DownloadRequest) async throws -> DownloadedFile {
        requests.append(request)
        if held.contains(request.url) {
            await withCheckedContinuation { continuation in
                waiting[request.url, default: []].append(continuation)
            }
        }
        try Task.checkCancellation()
        if var queued = errors[request.url], !queued.isEmpty {
            let error = queued.removeFirst()
            errors[request.url] = queued
            throw error
        }
        let size = sizes[request.url] ?? 1_000
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let location = directory.appending(component: UUID().uuidString)
        try Data(count: Int(size)).write(to: location)
        return DownloadedFile(location: location, byteCount: size)
    }
}
