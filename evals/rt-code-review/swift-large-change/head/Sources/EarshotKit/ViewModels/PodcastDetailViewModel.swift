import Foundation
import Observation

/// One podcast's screen: its episodes, with a download button and played
/// state on each, and the podcast's auto-download switch.
@MainActor
@Observable
public final class PodcastDetailViewModel {
    public enum Filter: String, CaseIterable, Sendable {
        case all
        case unplayed
        case downloaded
    }

    /// What the button on an episode row does.
    public enum EpisodeAction: Hashable, Sendable {
        case download
        case cancel
        case remove
        case retry
    }

    public let podcastID: Podcast.ID
    public private(set) var title = ""
    public private(set) var author = ""
    public private(set) var episodes: [EpisodeSummary] = []
    public private(set) var autoDownload = false
    public private(set) var lastError: RefreshFailure?
    public private(set) var lastRefreshedAt: Date?
    public private(set) var isRefreshing = false
    public private(set) var isMissing = false
    public private(set) var message: String?
    public var filter: Filter = .all

    private let library: LibraryController
    private var observation: Task<Void, Never>?
    private var loadCount = 0

    public init(podcastID: Podcast.ID, library: LibraryController) {
        self.podcastID = podcastID
        self.library = library
    }

    public var visibleEpisodes: [EpisodeSummary] {
        switch filter {
        case .all: return episodes
        case .unplayed: return episodes.filter { !$0.isFinished }
        case .downloaded: return episodes.filter { $0.downloadState == .downloaded }
        }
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
        let summaries = await library.subscriptionSummaries()
        let episodeRows = await library.episodeSummaries(for: podcastID)
        guard load == loadCount else { return }

        guard let summary = summaries.first(where: { $0.id == podcastID }) else {
            isMissing = true
            episodes = []
            return
        }
        isMissing = false
        title = summary.title
        author = summary.author
        autoDownload = summary.autoDownload
        lastError = summary.lastError
        lastRefreshedAt = summary.lastRefreshedAt
        episodes = episodeRows
    }

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            try await library.refresh(podcastID)
        } catch {
            message = UserMessage.text(for: error)
        }
        await reload()
    }

    /// Turns auto-download on or off. The switch shows the new value at once;
    /// when the change fails, the next reload shows the stored value.
    public func setAutoDownload(_ enabled: Bool) async {
        autoDownload = enabled
        do {
            try await library.setAutoDownload(enabled, for: podcastID)
        } catch {
            message = UserMessage.text(for: error)
        }
        await reload()
    }

    public func action(for episode: EpisodeSummary) -> EpisodeAction {
        switch episode.downloadState {
        case .notDownloaded: return .download
        case .queued, .downloading: return .cancel
        case .downloaded: return .remove
        case .failed: return .retry
        }
    }

    public func perform(_ action: EpisodeAction, on episodeID: Episode.ID) async {
        do {
            switch action {
            case .download, .retry:
                try await library.download(episodeID)
            case .cancel:
                await library.cancelDownload(episodeID)
            case .remove:
                await library.removeDownload(episodeID)
            }
        } catch {
            message = UserMessage.text(for: error)
        }
        await reload()
    }

    public func togglePlayed(_ episode: EpisodeSummary) async {
        do {
            if episode.isFinished {
                try await library.savePosition(0, for: episode.id)
            } else {
                try await library.markPlayed(episode.id)
            }
        } catch {
            message = UserMessage.text(for: error)
        }
        await reload()
    }

    public func dismissMessage() {
        message = nil
    }

    /// The text under an episode's title: its state, else its length or time
    /// left.
    public func detail(for episode: EpisodeSummary) -> String {
        if case .failed(let reason) = episode.downloadState {
            return UserMessage.text(for: reason)
        }
        return DurationText.remaining(episode.position, duration: episode.duration) ?? ""
    }
}
