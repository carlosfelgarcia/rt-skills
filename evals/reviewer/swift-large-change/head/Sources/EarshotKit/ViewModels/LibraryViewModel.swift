import Foundation
import Observation

/// The library screen: the podcasts the account follows, a field to follow a
/// new one, and pull to refresh.
@MainActor
@Observable
public final class LibraryViewModel {
    public private(set) var rows: [SubscriptionSummary] = []
    public private(set) var status: LibraryStatus = .signedOut
    public private(set) var isRefreshing = false
    public private(set) var isSubscribing = false
    public private(set) var message: String?
    /// The feed address the user is typing.
    public var feedAddress = ""

    private let library: LibraryController
    private var observation: Task<Void, Never>?
    private var loadCount = 0

    public init(library: LibraryController) {
        self.library = library
    }

    /// Starts following the library's changes. Call `stop()` when the screen
    /// goes away.
    public func start() {
        guard observation == nil else { return }
        observation = Task { [weak self, library] in
            for await status in await library.updates() {
                guard let self else { return }
                self.status = status
                await self.reload()
            }
        }
    }

    public func stop() {
        observation?.cancel()
        observation = nil
    }

    /// Reads the rows again. When two reloads overlap, the one that started
    /// last wins.
    public func reload() async {
        loadCount += 1
        let load = loadCount
        let summaries = await library.subscriptionSummaries()
        guard load == loadCount else { return }
        rows = summaries
    }

    public var canSubscribe: Bool {
        !isSubscribing && !feedAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Follows the podcast at `feedAddress`, and clears the field when it
    /// succeeds.
    public func subscribe() async {
        guard canSubscribe else { return }
        let address = feedAddress
        isSubscribing = true
        message = nil
        defer { isSubscribing = false }
        do {
            let url = try FeedURLNormalizer.normalize(address)
            try await library.subscribe(to: url)
            if feedAddress == address {
                feedAddress = ""
            }
        } catch {
            message = UserMessage.text(for: error)
        }
        await reload()
    }

    public func unsubscribe(_ podcastID: Podcast.ID) async {
        do {
            try await library.unsubscribe(from: podcastID)
        } catch {
            message = UserMessage.text(for: error)
        }
        await reload()
    }

    /// Pull to refresh: reads every feed, due or not.
    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await library.refreshAll(includingNotDue: true)
        await reload()
    }

    /// Reads the feeds that are due. The app calls it at launch and when it
    /// comes to the foreground.
    public func refreshIfDue() async {
        await library.refreshAll()
    }

    public func dismissMessage() {
        message = nil
    }

    /// The second line of a row: the feed's error while it fails, else the
    /// unplayed count.
    public func subtitle(for row: SubscriptionSummary) -> String {
        if let error = row.lastError {
            return UserMessage.text(for: error)
        }
        switch row.unplayedCount {
        case 0: return "All played"
        case 1: return "1 unplayed"
        default: return "\(row.unplayedCount) unplayed"
        }
    }
}
