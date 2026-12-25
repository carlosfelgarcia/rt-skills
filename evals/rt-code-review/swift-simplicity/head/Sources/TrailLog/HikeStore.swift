import Foundation

/// Where the log keeps its hikes between launches.
public protocol HikeStore {
    func load() throws -> [Hike]
    func save(_ hikes: [Hike]) throws
}

/// Keeps the hikes in one JSON file.
public struct FileHikeStore: HikeStore {
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() throws -> [Hike] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([Hike].self, from: Data(contentsOf: url))
    }

    public func save(_ hikes: [Hike]) throws {
        try JSONEncoder().encode(hikes).write(to: url, options: .atomic)
    }
}
