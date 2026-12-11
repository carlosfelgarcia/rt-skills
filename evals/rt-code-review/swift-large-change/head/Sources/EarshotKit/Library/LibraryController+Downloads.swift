import Foundation

/// The download queue: at most `maxConcurrentDownloads` episodes download at
/// once, and the space each one needs is held against the storage limit from
/// the moment it is queued, so the queue never plans past the limit.
extension LibraryController {
    /// An estimate for an episode whose feed gives no file size: about an
    /// hour of 128 kbit/s audio.
    static let unknownSizeEstimate: Int64 = 60_000_000

    /// The bytes still free under the storage limit.
    var availableBytes: Int64 {
        settings.storageLimit.bytes - usedBytes - reservedBytes
    }

    // MARK: - Public

    /// Queues the episode's audio for download. When it does not fit under
    /// the storage limit, the oldest played downloads are removed first. It
    /// does nothing when the episode is already downloaded or queued.
    public func download(_ episodeID: Episode.ID) async throws {
        guard let episode = episodes[episodeID] else {
            throw LibraryError.unknownEpisode(episodeID)
        }
        guard isIdle(episodeID) else { return }
        let expected = episode.enclosure.byteCount ?? Self.unknownSizeEstimate

        try await makeRoom(for: expected)
        guard episodes[episodeID] != nil, isIdle(episodeID) else { return }

        failures[episodeID] = nil
        reservedBytes += expected
        queue.append(QueuedDownload(episodeID: episodeID, expectedBytes: expected, queuedAt: now()))
        pumpQueue()
        persist()
        publish()
    }

    /// Stops the episode's download, whether it is queued or running. A
    /// running transfer keeps its resume data, so a later download continues
    /// where it stopped.
    public func cancelDownload(_ episodeID: Episode.ID) {
        if let item = queue.remove(episodeID) {
            reservedBytes -= item.expectedBytes
            persist()
            publish()
            return
        }
        active[episodeID]?.task.cancel()
    }

    /// Removes the episode's downloaded file. It does nothing when the
    /// episode is not downloaded.
    public func removeDownload(_ episodeID: Episode.ID) async {
        guard let record = downloads.removeValue(forKey: episodeID) else { return }
        usedBytes -= record.byteCount
        persist()
        publish()
        await files.remove([record.fileName])
    }

    /// Stops the running downloads and starts no new ones until
    /// `resumeDownloads()`. The stopped ones go back to the front of the queue.
    public func pauseDownloads() {
        guard !isPaused else { return }
        isPaused = true
        for entry in active.values {
            entry.task.cancel()
        }
        publish()
    }

    public func resumeDownloads() {
        guard isPaused else { return }
        isPaused = false
        pumpQueue()
        publish()
    }

    /// Sets the storage limit. A lower limit removes nothing at once: the next
    /// downloads make room under it.
    public func setStorageLimit(_ limit: StorageLimit) {
        settings.storageLimit = limit
        persist()
        publish()
    }

    public func downloadOverview() -> DownloadOverview {
        func summaries(_ ids: [Episode.ID]) -> [EpisodeSummary] {
            ids.compactMap { episodes[$0] }.map(summary(of:))
        }
        let failed = failures
            .filter { downloadState(of: $0.key) == .failed($0.value.reason) }
            .sorted { $0.value.occurredAt > $1.value.occurredAt }
            .map(\.key)
        return DownloadOverview(
            downloading: summaries(active.values.sorted { $0.item.queuedAt < $1.item.queuedAt }.map(\.item.episodeID)),
            queued: summaries(queue.items.map(\.episodeID)),
            failed: summaries(failed),
            downloaded: summaries(downloads.values.sorted { $0.downloadedAt > $1.downloadedAt }.map(\.episodeID)),
            usedBytes: usedBytes,
            limitBytes: settings.storageLimit.bytes,
            isPaused: isPaused
        )
    }

    // MARK: - Queue

    /// Downloads each episode in turn, and records a failure on the episodes
    /// that cannot be queued, such as when the storage limit is reached.
    func downloadAll(_ ids: [Episode.ID]) async {
        for id in ids {
            do {
                try await download(id)
            } catch {
                failures[id] = DownloadFailure(error, at: now())
                publish()
            }
        }
    }

    private func isIdle(_ episodeID: Episode.ID) -> Bool {
        downloads[episodeID] == nil && active[episodeID] == nil && !queue.contains(episodeID)
    }

    /// Removes played downloads until `bytes` fit under the storage limit.
    func makeRoom(for bytes: Int64) async throws {
        while bytes > availableBytes {
            let shortfall = bytes - availableBytes
            guard let victims = EvictionPlanner.victims(from: evictionCandidates(), toFree: shortfall),
                  !victims.isEmpty
            else {
                throw LibraryError.storageFull(needed: bytes, available: availableBytes)
            }
            for record in victims {
                downloads[record.episodeID] = nil
                usedBytes -= record.byteCount
            }
            persist()
            publish()
            await files.remove(victims.map(\.fileName))
        }
    }

    func evictionCandidates() -> [EvictionCandidate] {
        downloads.values.compactMap { record in
            guard let position = positions[record.episodeID], position.isFinished else { return nil }
            return EvictionCandidate(record: record, finishedAt: position.updatedAt)
        }
    }

    /// Starts queued downloads while there are free slots.
    func pumpQueue() {
        while account != nil, !isPaused, active.count < maxConcurrentDownloads, let item = queue.popFirst() {
            start(item)
        }
    }

    private func start(_ item: QueuedDownload) {
        guard let episode = episodes[item.episodeID] else {
            reservedBytes -= item.expectedBytes
            return
        }
        let token = UUID()
        let request = DownloadRequest(url: episode.enclosure.url, resumeData: resumeData[item.episodeID])
        let task = Task {
            await self.runDownload(item, token: token, request: request)
        }
        active[item.episodeID] = ActiveDownload(token: token, item: item, task: task)
    }

    private func runDownload(_ item: QueuedDownload, token: UUID, request: DownloadRequest) async {
        do {
            let file = try await downloader.download(request)
            await finish(item, token: token, file: file)
        } catch is CancellationError {
            requeueIfPaused(item, token: token)
        } catch {
            fail(item, token: token, error: error)
        }
    }

    private func finish(_ item: QueuedDownload, token: UUID, file: DownloadedFile) async {
        let episodeID = item.episodeID
        guard let entry = active[episodeID], entry.token == token else {
            await files.discard(file.location)
            return
        }
        active[episodeID] = nil
        reservedBytes -= entry.item.expectedBytes
        guard let episode = episodes[episodeID] else {
            pumpQueue()
            publish()
            await files.discard(file.location)
            return
        }

        let record = DownloadRecord(
            episodeID: episodeID,
            podcastID: episode.podcastID,
            fileName: DownloadFiles.fileName(for: episode),
            byteCount: file.byteCount,
            downloadedAt: now()
        )
        downloads[episodeID] = record
        usedBytes += record.byteCount
        resumeData[episodeID] = nil
        failures[episodeID] = nil
        pumpQueue()
        publish()

        do {
            try await files.moveIn(file.location, as: record.fileName)
            persist()
        } catch {
            logger.error("Could not keep a download: \(String(describing: error))")
            failures[episodeID] = DownloadFailure(error, at: now())
            publish()
        }
    }

    private func fail(_ item: QueuedDownload, token: UUID, error: any Error) {
        let episodeID = item.episodeID
        guard let entry = active[episodeID], entry.token == token else { return }
        active[episodeID] = nil
        reservedBytes -= entry.item.expectedBytes
        if case DownloadError.interrupted(let data?) = error {
            resumeData[episodeID] = data
        }
        failures[episodeID] = DownloadFailure(error, at: now())
        logger.notice("Download failed: \(String(describing: error))")
        pumpQueue()
        persist()
        publish()
    }

    /// Settles a download whose task was cancelled: by `pauseDownloads()`,
    /// which puts it back at the front of the queue with its space still held,
    /// or by `cancelDownload(_:)` or an unsubscribe, which drop it.
    private func requeueIfPaused(_ item: QueuedDownload, token: UUID) {
        let episodeID = item.episodeID
        guard let entry = active[episodeID], entry.token == token else { return }
        active[episodeID] = nil
        if isPaused {
            queue.pushFront(entry.item)
        } else {
            reservedBytes -= entry.item.expectedBytes
        }
        pumpQueue()
        persist()
        publish()
    }
}
