import Foundation
import OSLog

/// Owns one account's podcast library on this device: its subscriptions, their
/// episodes, the downloaded audio and the playback positions.
///
/// Every public method can be called at any time, from any task. Work that
/// belongs to an account stops at its next suspension point once the account
/// signs out. Feeds and positions are in this file; the download queue is in
/// `LibraryController+Downloads.swift`.
public actor LibraryController {
    struct ActiveDownload {
        let token: UUID
        let item: QueuedDownload
        let task: Task<Void, Never>
    }

    let client: any LibraryClient
    let downloader: any EpisodeDownloader
    let store: any LibraryStore
    let files: DownloadFiles
    let retry: RetryPolicy
    let schedule: RefreshSchedule
    let maxConcurrentDownloads: Int
    let maxConcurrentRefreshes: Int
    let positionUploadDelay: Duration
    let now: @Sendable () -> Date
    let logger = Logger(subsystem: "app.earshot", category: "library")

    var account: Account?
    /// Goes up on every sign-in and sign-out. Work compares it with the value
    /// it started under after each `await`.
    var generation = 0
    var settings = LibrarySettings.standard
    var subscriptions: [Podcast.ID: Subscription] = [:]
    var episodes: [Episode.ID: Episode] = [:]
    var refreshing: Set<Podcast.ID> = []
    var positions: [Episode.ID: PlaybackPosition] = [:]
    /// The positions the server has not received yet.
    var pendingPositions: [Episode.ID: PlaybackPosition] = [:]
    var positionUpload: Task<Void, any Error>?
    var downloads: [Episode.ID: DownloadRecord] = [:]
    var queue = DownloadQueue()
    var active: [Episode.ID: ActiveDownload] = [:]
    var failures: [Episode.ID: DownloadFailure] = [:]
    var resumeData: [Episode.ID: Data] = [:]
    /// The bytes of the files in `downloads`.
    var usedBytes: Int64 = 0
    /// The bytes held for the downloads that are queued or running.
    var reservedBytes: Int64 = 0
    var isPaused = false
    var persistenceError: String?
    var observers: [UUID: AsyncStream<LibraryStatus>.Continuation] = [:]

    /// - Parameters:
    ///   - maxConcurrentDownloads: How many episodes download at once.
    ///   - maxConcurrentRefreshes: How many feeds `refreshAll()` reads at once.
    ///   - positionUploadDelay: How long a new playback position waits before
    ///     it is sent, so that positions saved close together go in one request.
    ///   - now: The clock. Tests pass a fixed one.
    public init(
        client: any LibraryClient,
        downloader: any EpisodeDownloader,
        store: any LibraryStore,
        files: DownloadFiles,
        retry: RetryPolicy = .standard,
        schedule: RefreshSchedule = .standard,
        maxConcurrentDownloads: Int = 2,
        maxConcurrentRefreshes: Int = 4,
        positionUploadDelay: Duration = .seconds(5),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.client = client
        self.downloader = downloader
        self.store = store
        self.files = files
        self.retry = retry
        self.schedule = schedule
        self.maxConcurrentDownloads = max(1, maxConcurrentDownloads)
        self.maxConcurrentRefreshes = max(1, maxConcurrentRefreshes)
        self.positionUploadDelay = positionUploadDelay
        self.now = now
    }

    deinit {
        for continuation in observers.values {
            continuation.finish()
        }
    }

    // MARK: - Account

    /// Loads `newAccount`'s library and starts the downloads it had queued.
    public func signIn(_ newAccount: Account) throws {
        guard account == nil else { throw LibraryError.alreadySignedIn }
        let snapshot = try store.load(for: newAccount.id)

        generation += 1
        account = newAccount
        restore(from: snapshot)
        pumpQueue()
        schedulePositionUpload()
        publish()
    }

    /// Stops all work for the account, and removes its library and downloads
    /// from the device. Positions the server has not received are dropped:
    /// call `uploadPendingPositions()` first to send them.
    public func signOut() async {
        guard let current = account else { return }
        generation += 1
        for entry in active.values {
            entry.task.cancel()
        }
        positionUpload?.cancel()
        account = nil
        resetState()

        do {
            try store.removeAll(for: current.id)
        } catch {
            logger.error("Could not remove the library file: \(String(describing: error))")
        }
        await files.removeAll()
        publish()
    }

    // MARK: - Subscriptions

    /// Follows the podcast whose feed is at `url`, and returns its ID. When the
    /// account already follows it, nothing changes.
    @discardableResult
    public func subscribe(to url: URL) async throws -> Podcast.ID {
        let feedURL = try FeedURLNormalizer.normalize(url)
        if let existing = subscriptions.values.first(where: { $0.feedURL == feedURL }) {
            return existing.id
        }
        let gen = try currentGeneration()

        let response = try await retry.run { [client] in
            try await client.fetchFeed(at: feedURL, etag: nil)
        }
        guard case .modified(let feed, let etag) = response else {
            throw LibraryError.invalidFeed(feedURL)
        }
        try await retry.run { [client] in
            try await client.addSubscription(feed.podcastID)
        }
        try ensureCurrent(gen)

        if subscriptions[feed.podcastID] == nil {
            let subscription = Subscription(
                id: feed.podcastID,
                feedURL: feedURL,
                title: feed.title,
                author: feed.author,
                artworkURL: feed.artworkURL,
                subscribedAt: now()
            )
            apply(feed, etag: etag, to: subscription)
            persist()
            publish()
        }
        return feed.podcastID
    }

    /// Stops following the podcast, and removes its episodes, downloads and
    /// queued downloads.
    public func unsubscribe(from podcastID: Podcast.ID) async throws {
        guard subscriptions[podcastID] != nil else { return }
        let gen = generation

        try await retry.run { [client] in
            try await client.removeSubscription(podcastID)
        }
        try ensureCurrent(gen)
        guard subscriptions.removeValue(forKey: podcastID) != nil else { return }

        var removedFiles: [String] = []
        for episodeID in episodes.values.filter({ $0.podcastID == podcastID }).map(\.id) {
            episodes[episodeID] = nil
            positions[episodeID] = nil
            pendingPositions[episodeID] = nil
            failures[episodeID] = nil
            resumeData[episodeID] = nil
            if let item = queue.remove(episodeID) {
                reservedBytes -= item.expectedBytes
            }
            active[episodeID]?.task.cancel()
            if let record = downloads.removeValue(forKey: episodeID) {
                usedBytes -= record.byteCount
                removedFiles.append(record.fileName)
            }
        }
        persist()
        publish()
        await files.remove(removedFiles)
    }

    public func setAutoDownload(_ enabled: Bool, for podcastID: Podcast.ID) throws {
        guard subscriptions[podcastID] != nil else {
            throw LibraryError.notSubscribed(podcastID)
        }
        subscriptions[podcastID]?.autoDownload = enabled
        persist()
        publish()
    }

    // MARK: - Refresh

    /// Reads the podcast's feed and adds its new episodes. When the podcast
    /// downloads new episodes on its own, they are queued.
    public func refresh(_ podcastID: Podcast.ID) async throws {
        guard let subscription = subscriptions[podcastID] else {
            throw LibraryError.notSubscribed(podcastID)
        }
        guard refreshing.insert(podcastID).inserted else { return }
        let gen = generation
        defer {
            if gen == generation {
                refreshing.remove(podcastID)
                publish()
            }
        }
        publish()

        let response: FeedResponse
        do {
            response = try await retry.run { [client] in
                try await client.fetchFeed(at: subscription.feedURL, etag: subscription.etag)
            }
        } catch {
            try ensureCurrent(gen)
            if !(error is CancellationError) {
                recordRefreshFailure(podcastID, error)
            }
            throw error
        }
        try ensureCurrent(gen)

        switch response {
        case .notModified:
            markFresh(podcastID)
            persist()
        case .modified(let feed, let etag):
            let added = apply(feed, etag: etag, to: subscription)
            persist()
            if subscriptions[podcastID]?.autoDownload == true, !added.isEmpty {
                await downloadAll(added)
            }
        }
    }

    /// Refreshes every feed that `RefreshSchedule` says is due, a few at a
    /// time. With `includingNotDue`, it refreshes every feed, as for a pull to
    /// refresh. A failing feed is recorded on its subscription.
    public func refreshAll(includingNotDue: Bool = false) async {
        let date = now()
        let ids = subscriptions.values
            .filter { includingNotDue || schedule.isDue($0, at: date) }
            .sorted { $0.subscribedAt < $1.subscribedAt }
            .map(\.id)
        guard !ids.isEmpty else { return }

        await withTaskGroup(of: Void.self) { group in
            var waiting = ids[...]
            for _ in 0..<min(maxConcurrentRefreshes, waiting.count) {
                let id = waiting.removeFirst()
                group.addTask { try? await self.refresh(id) }
            }
            while await group.next() != nil, let id = waiting.popFirst() {
                group.addTask { try? await self.refresh(id) }
            }
        }
    }

    /// Writes a full feed response into the library: the subscription's
    /// details and validator, and the feed's episodes. It returns the IDs of
    /// the episodes that were not in the library before.
    @discardableResult
    private func apply(_ feed: Feed, etag: String?, to subscription: Subscription) -> [Episode.ID] {
        var updated = subscription
        let date = now()
        updated.title = feed.title
        updated.author = feed.author
        updated.artworkURL = feed.artworkURL
        updated.etag = etag
        updated.lastAttemptAt = date
        updated.lastRefreshedAt = date
        updated.consecutiveFailures = 0
        updated.lastError = nil
        subscriptions[subscription.id] = updated

        var added: [Episode.ID] = []
        for episode in feed.episodes where episode.podcastID == subscription.id {
            if episodes[episode.id] == nil {
                added.append(episode.id)
            }
            episodes[episode.id] = episode
        }
        return added
    }

    /// Records a refresh that found the feed unchanged.
    private func markFresh(_ podcastID: Podcast.ID) {
        guard var subscription = subscriptions[podcastID] else { return }
        let date = now()
        subscription.lastAttemptAt = date
        subscription.lastRefreshedAt = date
        subscriptions[podcastID] = subscription
    }

    private func recordRefreshFailure(_ podcastID: Podcast.ID, _ error: any Error) {
        guard var subscription = subscriptions[podcastID] else { return }
        let date = now()
        subscription.lastAttemptAt = date
        subscription.consecutiveFailures += 1
        subscription.lastError = RefreshFailure(error, at: date)
        subscriptions[podcastID] = subscription
        persist()
        logger.notice("Refresh failed: \(String(describing: error))")
    }

    // MARK: - Playback positions

    /// Records where the listener is in an episode. The position is sent to
    /// the server a few seconds later, with any others saved by then.
    public func savePosition(_ seconds: TimeInterval, for episodeID: Episode.ID) throws {
        guard let episode = episodes[episodeID] else {
            throw LibraryError.unknownEpisode(episodeID)
        }
        guard seconds.isFinite else { throw LibraryError.invalidPosition }
        var clamped = max(0, seconds)
        if episode.duration > 0 {
            clamped = min(clamped, episode.duration)
        }
        record(PlaybackPosition(episodeID: episodeID, seconds: clamped, isFinished: false, updatedAt: now()))
    }

    /// Marks the episode as played. With `deletePlayedDownloads` on, its
    /// download is removed.
    public func markPlayed(_ episodeID: Episode.ID) async throws {
        guard let episode = episodes[episodeID] else {
            throw LibraryError.unknownEpisode(episodeID)
        }
        record(PlaybackPosition(episodeID: episodeID, seconds: episode.duration, isFinished: true, updatedAt: now()))
        if settings.deletePlayedDownloads {
            await removeDownload(episodeID)
        }
    }

    /// Sends the positions the server has not received, and returns when they
    /// are sent. An upload that is already waiting is not started again, so
    /// this can take up to `positionUploadDelay`. Call it before the app goes
    /// to the background.
    public func uploadPendingPositions() async throws {
        if positionUpload == nil {
            schedulePositionUpload(after: .zero)
        }
        try await positionUpload?.value
    }

    private func record(_ position: PlaybackPosition) {
        positions[position.episodeID] = position
        pendingPositions[position.episodeID] = position
        persist()
        schedulePositionUpload()
        publish()
    }

    /// Starts one upload of the pending positions after `delay`, unless one
    /// is already waiting or running. Positions saved in the meantime go with
    /// it, or with the next one.
    func schedulePositionUpload(after delay: Duration? = nil) {
        guard positionUpload == nil, account != nil, !pendingPositions.isEmpty else { return }
        let gen = generation
        let wait = delay ?? positionUploadDelay
        positionUpload = Task {
            try await self.sendPendingPositions(after: wait, generation: gen)
        }
    }

    private func sendPendingPositions(after delay: Duration, generation gen: Int) async throws {
        try await Task.sleep(for: delay)
        try ensureCurrent(gen)
        let batch = pendingPositions
        guard !batch.isEmpty else {
            positionUpload = nil
            return
        }

        try await retry.run { [client] in
            try await client.uploadPositions(Array(batch.values))
        }
        try ensureCurrent(gen)

        for (episodeID, position) in batch where pendingPositions[episodeID] == position {
            pendingPositions[episodeID] = nil
        }
        positionUpload = nil
        persist()
        schedulePositionUpload()
        publish()
    }

    // MARK: - Reading the library

    public var status: LibraryStatus { makeStatus() }

    /// A stream of the library's status: the current one first, then one after
    /// each change. A slow reader gets the newest status and skips the rest.
    public func updates() -> AsyncStream<LibraryStatus> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(
            of: LibraryStatus.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(id) }
        }
        observers[id] = continuation
        continuation.yield(makeStatus())
        return stream
    }

    public func subscriptionSummaries() -> [SubscriptionSummary] {
        let byPodcast = Dictionary(grouping: episodes.values, by: \.podcastID)
        return subscriptions.values
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            .map { subscription in
                let podcastEpisodes = byPodcast[subscription.id] ?? []
                return SubscriptionSummary(
                    id: subscription.id,
                    title: subscription.podcast.displayTitle,
                    author: subscription.author,
                    artworkURL: subscription.artworkURL,
                    episodeCount: podcastEpisodes.count,
                    unplayedCount: podcastEpisodes.filter { positions[$0.id]?.isFinished != true }.count,
                    autoDownload: subscription.autoDownload,
                    isRefreshing: refreshing.contains(subscription.id),
                    lastRefreshedAt: subscription.lastRefreshedAt,
                    lastError: subscription.lastError
                )
            }
    }

    /// The podcast's episodes, newest first.
    public func episodeSummaries(for podcastID: Podcast.ID) -> [EpisodeSummary] {
        episodes.values
            .filter { $0.podcastID == podcastID }
            .sorted { $0.publishedAt > $1.publishedAt }
            .map(summary(of:))
    }

    /// The downloaded file to play, or nil when the episode must stream.
    public func localFile(for episodeID: Episode.ID) -> URL? {
        downloads[episodeID].map { files.url(for: $0.fileName) }
    }

    public func currentSettings() -> LibrarySettings {
        settings
    }

    public func setDeletePlayedDownloads(_ enabled: Bool) {
        settings.deletePlayedDownloads = enabled
        persist()
        publish()
    }

    func summary(of episode: Episode) -> EpisodeSummary {
        EpisodeSummary(
            id: episode.id,
            podcastID: episode.podcastID,
            title: episode.title,
            publishedAt: episode.publishedAt,
            duration: episode.duration,
            position: positions[episode.id],
            downloadState: downloadState(of: episode.id)
        )
    }

    func downloadState(of episodeID: Episode.ID) -> DownloadState {
        if downloads[episodeID] != nil { return .downloaded }
        if active[episodeID] != nil { return .downloading }
        if queue.contains(episodeID) { return .queued }
        if let failure = failures[episodeID] { return .failed(failure.reason) }
        return .notDownloaded
    }

    // MARK: - State

    func currentGeneration() throws -> Int {
        guard account != nil else { throw LibraryError.signedOut }
        return generation
    }

    /// Throws when the account that `gen` belongs to is no longer signed in.
    func ensureCurrent(_ gen: Int) throws {
        guard gen == generation, account != nil else { throw LibraryError.signedOut }
    }

    /// Saves the library. A failure is shown in the status until a later
    /// save succeeds; the state in memory stays as it is.
    func persist() {
        guard let account else { return }
        do {
            try store.save(snapshot(), for: account.id)
            persistenceError = nil
        } catch {
            persistenceError = error.localizedDescription
            logger.error("Could not save the library: \(String(describing: error))")
        }
    }

    func snapshot() -> LibrarySnapshot {
        LibrarySnapshot(
            subscriptions: subscriptions.values.sorted { $0.subscribedAt < $1.subscribedAt },
            episodes: episodes.values.sorted { $0.id.rawValue < $1.id.rawValue },
            downloads: downloads.values.sorted { $0.downloadedAt < $1.downloadedAt },
            queued: active.values.map(\.item).sorted { $0.queuedAt < $1.queuedAt } + queue.items,
            positions: positions.values.sorted { $0.episodeID.rawValue < $1.episodeID.rawValue },
            pendingPositionIDs: pendingPositions.keys.sorted { $0.rawValue < $1.rawValue },
            settings: settings
        )
    }

    private func restore(from snapshot: LibrarySnapshot) {
        settings = snapshot.settings
        subscriptions = Dictionary(snapshot.subscriptions.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        episodes = Dictionary(snapshot.episodes.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        positions = Dictionary(snapshot.positions.map { ($0.episodeID, $0) }, uniquingKeysWith: { _, last in last })
        let pendingIDs = Set(snapshot.pendingPositionIDs)
        pendingPositions = positions.filter { pendingIDs.contains($0.key) }
        downloads = Dictionary(snapshot.downloads.map { ($0.episodeID, $0) }, uniquingKeysWith: { _, last in last })
        usedBytes = downloads.values.reduce(0) { $0 + $1.byteCount }
        queue = DownloadQueue(snapshot.queued.filter { downloads[$0.episodeID] == nil && episodes[$0.episodeID] != nil })
        reservedBytes = queue.totalExpectedBytes
    }

    private func resetState() {
        settings = .standard
        subscriptions = [:]
        episodes = [:]
        refreshing = []
        positions = [:]
        pendingPositions = [:]
        positionUpload = nil
        downloads = [:]
        queue = DownloadQueue()
        active = [:]
        failures = [:]
        resumeData = [:]
        usedBytes = 0
        reservedBytes = 0
        isPaused = false
        persistenceError = nil
    }

    func publish() {
        let status = makeStatus()
        for continuation in observers.values {
            continuation.yield(status)
        }
    }

    private func makeStatus() -> LibraryStatus {
        LibraryStatus(
            accountID: account?.id,
            subscriptionCount: subscriptions.count,
            refreshingCount: refreshing.count,
            queuedCount: queue.count,
            downloadingCount: active.count,
            failedDownloadCount: failures.keys.filter { downloadState(of: $0) != .downloaded }.count,
            usedBytes: usedBytes,
            reservedBytes: reservedBytes,
            limitBytes: settings.storageLimit.bytes,
            isPaused: isPaused,
            pendingPositionCount: pendingPositions.count,
            persistenceError: persistenceError
        )
    }

    private func removeObserver(_ id: UUID) {
        observers[id] = nil
    }
}
