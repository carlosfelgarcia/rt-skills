import Foundation
import Observation

/// The downloads screen: what is downloading, queued, failed and stored, with
/// the storage used against the limit.
@MainActor
@Observable
public final class DownloadsViewModel {
    public private(set) var overview: DownloadOverview = .empty
    public private(set) var message: String?

    private let library: LibraryController
    private var observation: Task<Void, Never>?
    private var loadCount = 0

    public init(library: LibraryController) {
        self.library = library
    }

    public func start() {
        guard observation == nil else { return }
        observation = Task { [weak self, library] in
            for await _ in await library.updates() {
                guard let self else { return }
                await self.reload()
            }
        }
    }

    public func stop() {
        observation?.cancel()
        observation = nil
    }

    public func reload() async {
        loadCount += 1
        let load = loadCount
        let next = await library.downloadOverview()
        guard load == loadCount else { return }
        overview = next
    }

    public var isEmpty: Bool {
        overview.downloading.isEmpty && overview.queued.isEmpty && overview.failed.isEmpty && overview.downloaded.isEmpty
    }

    public var usageText: String {
        ByteCountText.usage(used: overview.usedBytes, limit: overview.limitBytes)
    }

    public var usageFraction: Double {
        ByteCountText.fraction(used: overview.usedBytes, limit: overview.limitBytes)
    }

    public var pauseButtonTitle: String {
        overview.isPaused ? "Resume Downloads" : "Pause Downloads"
    }

    public func setPaused(_ paused: Bool) async {
        if paused {
            await library.pauseDownloads()
        } else {
            await library.resumeDownloads()
        }
        await reload()
    }

    public func togglePause() async {
        await setPaused(!overview.isPaused)
    }

    /// Retries each failed download, one at a time.
    public func retry(_ episodeIDs: [Episode.ID]) async {
        for episodeID in episodeIDs {
            do {
                try await library.download(episodeID)
            } catch {
                message = UserMessage.text(for: error)
            }
        }
        await reload()
    }

    public func cancel(_ episodeID: Episode.ID) async {
        await library.cancelDownload(episodeID)
        await reload()
    }

    public func remove(_ episodeID: Episode.ID) async {
        await library.removeDownload(episodeID)
        await reload()
    }

    public func dismissMessage() {
        message = nil
    }

    public func failureText(for episode: EpisodeSummary) -> String? {
        guard case .failed(let reason) = episode.downloadState else {
            return nil
        }
        return UserMessage.text(for: reason)
    }
}
