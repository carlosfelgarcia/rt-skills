import Foundation

/// One audio file to fetch.
public struct DownloadRequest: Hashable, Sendable {
    public var url: URL
    /// The data from an interrupted transfer of the same file. With it, the
    /// transfer continues where it stopped.
    public var resumeData: Data?

    public init(url: URL, resumeData: Data? = nil) {
        self.url = url
        self.resumeData = resumeData
    }
}

/// A fetched file in a temporary place. The caller moves it or removes it.
public struct DownloadedFile: Hashable, Sendable {
    public var location: URL
    public var byteCount: Int64

    public init(location: URL, byteCount: Int64) {
        self.location = location
        self.byteCount = byteCount
    }
}

public enum DownloadError: Error, Hashable, Sendable {
    /// The transfer stopped part way, as when the connection dropped. Pass
    /// `resumeData`, when there is some, in the next request to continue.
    case interrupted(resumeData: Data?)
    /// The server does not accept the resume data, for example because the
    /// file changed since the transfer started.
    case resumeRejected
    case httpStatus(Int)
    /// The device has no space for the file.
    case notEnoughSpace
}

/// Fetches episode audio. A cancelled task ends the transfer and throws
/// `CancellationError`.
public protocol EpisodeDownloader: Sendable {
    func download(_ request: DownloadRequest) async throws -> DownloadedFile
}

/// `EpisodeDownloader` over `URLSession` download tasks.
public struct URLSessionEpisodeDownloader: EpisodeDownloader {
    private let session: URLSession
    private let stagingDirectory: URL

    /// - Parameter stagingDirectory: Where fetched files wait until
    ///   `DownloadFiles` moves them. It must be on the same volume as the
    ///   downloads folder, so the move does not copy.
    public init(session: URLSession = .shared, stagingDirectory: URL) {
        self.session = session
        self.stagingDirectory = stagingDirectory
    }

    public func download(_ request: DownloadRequest) async throws -> DownloadedFile {
        let location: URL
        let response: URLResponse
        do {
            if let resumeData = request.resumeData {
                (location, response) = try await session.download(resumeFrom: resumeData)
            } else {
                (location, response) = try await session.download(from: request.url)
            }
        } catch let error as URLError {
            throw Self.translate(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        switch http.statusCode {
        case 200, 206:
            break
        case 412, 416:
            // The validator or range no longer matches the file.
            throw request.resumeData == nil ? DownloadError.httpStatus(http.statusCode) : DownloadError.resumeRejected
        default:
            throw DownloadError.httpStatus(http.statusCode)
        }
        return try keep(location)
    }

    /// Moves the file out of the place `URLSession` removes it from when the
    /// call returns.
    private func keep(_ location: URL) throws -> DownloadedFile {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
        let kept = stagingDirectory.appending(component: UUID().uuidString)
        do {
            try fileManager.moveItem(at: location, to: kept)
        } catch let error as CocoaError where error.code == .fileWriteOutOfSpace {
            throw DownloadError.notEnoughSpace
        }
        let size = try kept.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        return DownloadedFile(location: kept, byteCount: Int64(size))
    }

    static func translate(_ error: URLError) -> any Error {
        if error.code == .cancelled {
            return CancellationError()
        }
        if let resumeData = error.downloadTaskResumeData {
            return DownloadError.interrupted(resumeData: resumeData)
        }
        if URLSessionHTTPClient.offlineCodes.contains(error.code) {
            return DownloadError.interrupted(resumeData: nil)
        }
        return error
    }
}
