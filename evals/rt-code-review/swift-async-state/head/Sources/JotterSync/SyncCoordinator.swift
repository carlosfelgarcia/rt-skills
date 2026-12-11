import Foundation
import OSLog

/// Keeps one account's notes in step between the local store and the server.
///
/// Local edits go into an outbox through `enqueue(_:)`. `sync()` uploads the
/// outbox, then downloads the server's changes since the saved cursor.
/// Attachments upload on their own through `uploadAttachment(_:data:)`, so a
/// large file does not hold up note text.
///
/// Every public method can be called at any time. Work that belongs to an
/// account stops at its next suspension point once that account signs out or
/// is replaced.
public actor SyncCoordinator {
    public enum Phase: Equatable, Sendable {
        case signedOut
        case idle
        case syncing
        case failed(SyncFailure)
    }

    public struct Status: Equatable, Sendable {
        public var accountID: Account.ID?
        public var phase: Phase
        public var pendingChanges: Int
        public var uploadingAttachments: Int
        public var lastSyncedAt: Date?

        public var isSignedIn: Bool { accountID != nil }
    }

    private let client: any SyncClient
    private let store: any NoteStore
    private let batchSize: Int
    private let maxAttempts: Int
    private let retryDelay: Duration
    private let now: @Sendable () -> Date
    private let logger = Logger(subsystem: "com.example.jotter", category: "sync")

    private var account: Account?
    /// Goes up on every sign-in, sign-out and account switch. Work compares
    /// it with the value it started under after each `await`.
    private var epoch = 0
    private var phase: Phase = .signedOut
    private var outbox: [NoteChange] = []
    private var cursor: SyncCursor?
    private var lastSyncedAt: Date?
    private var activeUploads: Set<Attachment.ID> = []
    private var observers: [UUID: AsyncStream<Status>.Continuation] = [:]

    /// - Parameters:
    ///   - batchSize: The most changes that one upload request carries.
    ///   - maxAttempts: How many times one request is tried when it fails
    ///     with a transient error, such as a timeout or a 503.
    ///   - retryDelay: The wait before the second attempt. Each later wait is
    ///     twice the one before.
    ///   - now: The clock for `lastSyncedAt`. Tests pass a fixed one.
    public init(
        client: any SyncClient,
        store: any NoteStore,
        batchSize: Int = 50,
        maxAttempts: Int = 3,
        retryDelay: Duration = .milliseconds(500),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.client = client
        self.store = store
        self.batchSize = max(1, batchSize)
        self.maxAttempts = max(1, maxAttempts)
        self.retryDelay = retryDelay
        self.now = now
    }

    deinit {
        for continuation in observers.values {
            continuation.finish()
        }
    }

    // MARK: - Account

    /// Starts syncing for `newAccount`, with the outbox and cursor that the
    /// store kept from the last session.
    public func signIn(_ newAccount: Account) throws {
        guard account == nil else { throw SyncFailure.alreadySignedIn }
        let savedOutbox = try store.loadOutbox()
        let savedCursor = try store.loadCursor()

        epoch += 1
        account = newAccount
        outbox = savedOutbox
        cursor = savedCursor
        lastSyncedAt = nil
        setPhase(.idle)
    }

    /// Stops all work for the current account and deletes its local data.
    public func signOut() throws {
        guard account != nil else { return }
        try store.removeAll()

        epoch += 1
        account = nil
        outbox = []
        cursor = nil
        activeUploads = []
        lastSyncedAt = nil
        setPhase(.signedOut)
    }

    /// Replaces the signed-in account with `newAccount` in one step, so status
    /// observers never see `.signedOut` in between. The local data of the old
    /// account is deleted.
    public func switchAccount(to newAccount: Account) throws {
        guard let current = account else { throw SyncFailure.signedOut }
        guard current.id != newAccount.id else { return }
        try store.removeAll()

        epoch += 1
        account = newAccount
        outbox = []
        activeUploads = []
        lastSyncedAt = nil
        setPhase(.idle)
    }

    // MARK: - Outbox

    /// Adds a local edit to the outbox. A second edit to the same note before
    /// the next upload replaces the first, so the server gets only the latest.
    public func enqueue(_ change: NoteChange) throws {
        guard account != nil else { throw SyncFailure.signedOut }
        if let index = outbox.firstIndex(where: { $0.noteID == change.noteID }) {
            outbox[index] = change
        } else {
            outbox.append(change)
        }
        try store.saveOutbox(outbox)
        publish()
    }

    /// The edit to `noteID` that waits for upload, if there is one.
    public func pendingChange(for noteID: Note.ID) -> NoteChange? {
        outbox.first { $0.noteID == noteID }
    }

    // MARK: - Sync

    /// Uploads the outbox, then downloads every server change since the saved
    /// cursor. Returns at once when a sync is already running.
    public func sync() async throws {
        guard let account else { throw SyncFailure.signedOut }
        guard phase != .syncing else { return }
        let startEpoch = epoch
        setPhase(.syncing)

        do {
            try await pushOutbox(for: account, epoch: startEpoch)
            try await pullChanges(for: account, epoch: startEpoch)
            try ensureCurrent(startEpoch)
            lastSyncedAt = now()
            setPhase(.idle)
            logger.info("Sync finished")
        } catch {
            if startEpoch == epoch {
                setPhase(.failed(SyncFailure(error)))
            }
            logger.error("Sync failed: \(String(describing: error))")
            throw error
        }
    }

    /// Syncs when the last successful sync is older than `maxAge`, or when
    /// there has been none since sign-in.
    public func syncIfStale(maxAge: TimeInterval) async throws {
        if let lastSyncedAt, now().timeIntervalSince(lastSyncedAt) < maxAge {
            return
        }
        try await sync()
    }

    private func pushOutbox(for account: Account, epoch startEpoch: Int) async throws {
        while !outbox.isEmpty {
            try Task.checkCancellation()
            let batch = Array(outbox.prefix(batchSize))

            try await retrying("upload") { [client] in
                try await client.upload(batch, for: account.id)
            }
            try ensureCurrent(startEpoch)

            let sent = Set(batch.map(\.noteID))
            outbox.removeAll { sent.contains($0.noteID) }
            try store.saveOutbox(outbox)
            publish()
        }
    }

    private func pullChanges(for account: Account, epoch startEpoch: Int) async throws {
        var hasMore = true
        while hasMore {
            try Task.checkCancellation()
            let page = try await retrying("fetchChanges") { [client, cursor] in
                try await client.fetchChanges(for: account.id, since: cursor)
            }
            try ensureCurrent(startEpoch)

            cursor = page.nextCursor
            try store.saveCursor(page.nextCursor)

            let missing = Set(page.changes.flatMap(\.attachments).map(\.id))
                .filter { !store.hasData(for: $0) }
            let downloaded = try await downloadAttachments(missing, for: account)
            try ensureCurrent(startEpoch)

            try store.apply(page.changes, attachmentData: downloaded)
            logger.info("Applied \(page.changes.count) remote changes")
            hasMore = page.hasMore
        }
    }

    private func downloadAttachments(
        _ ids: Set<Attachment.ID>,
        for account: Account
    ) async throws -> [Attachment.ID: Data] {
        guard !ids.isEmpty else { return [:] }
        let client = self.client
        return try await withThrowingTaskGroup(of: (Attachment.ID, Data).self) { group in
            for id in ids {
                group.addTask {
                    let data = try await self.retrying("download") {
                        try await client.download(id, for: account.id)
                    }
                    return (id, data)
                }
            }
            var result: [Attachment.ID: Data] = [:]
            for try await (id, data) in group {
                result[id] = data
            }
            return result
        }
    }

    // MARK: - Attachments

    /// Uploads an attachment's bytes and records its remote URL in the store.
    /// Returns at once when the attachment already has a remote URL or is
    /// already uploading.
    public func uploadAttachment(_ attachment: Attachment, data: Data) async throws {
        guard let account else { throw SyncFailure.signedOut }
        guard attachment.remoteURL == nil, !activeUploads.contains(attachment.id) else { return }
        let startEpoch = epoch
        activeUploads.insert(attachment.id)
        publish()

        let ticket = try await retrying("reserveUpload") { [client] in
            try await client.reserveUpload(for: attachment, account: account.id)
        }
        try ensureCurrent(startEpoch)
        try await retrying("put") { [client] in
            try await client.put(data, to: ticket)
        }
        try ensureCurrent(startEpoch)

        try store.markUploaded(attachment.id, remoteURL: ticket.remoteURL)
        activeUploads.remove(attachment.id)
        publish()
    }

    // MARK: - Retry

    /// Runs `operation` until it succeeds, fails with an error that is not
    /// transient, or has run `maxAttempts` times.
    private nonisolated func retrying<T: Sendable>(
        _ name: String,
        _ operation: @Sendable () async throws -> T
    ) async throws -> T {
        var attempt = 1
        while true {
            do {
                return try await operation()
            } catch where attempt < maxAttempts && Self.isTransient(error) {
                logger.notice("\(name, privacy: .public) failed on attempt \(attempt); retrying")
                try await Task.sleep(for: retryDelay * (1 << (attempt - 1)))
                attempt += 1
            }
        }
    }

    private static func isTransient(_ error: any Error) -> Bool {
        switch error {
        case let error as URLError:
            return [.timedOut, .networkConnectionLost, .cannotConnectToHost].contains(error.code)
        case let error as HTTPStatusError:
            return error.statusCode == 429 || (500...599).contains(error.statusCode)
        default:
            return false
        }
    }

    // MARK: - Status

    public var status: Status {
        Status(
            accountID: account?.id,
            phase: phase,
            pendingChanges: outbox.count,
            uploadingAttachments: activeUploads.count,
            lastSyncedAt: lastSyncedAt
        )
    }

    /// A stream of status values that starts with the current one. It keeps
    /// only the newest value for a slow reader.
    public func statusUpdates() -> AsyncStream<Status> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Status.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let id = UUID()
        observers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(id) }
        }
        continuation.yield(status)
        return stream
    }

    private func removeObserver(_ id: UUID) {
        observers[id] = nil
    }

    private func setPhase(_ newPhase: Phase) {
        phase = newPhase
        publish()
    }

    private func publish() {
        let current = status
        for continuation in observers.values {
            continuation.yield(current)
        }
    }

    private func ensureCurrent(_ startEpoch: Int) throws {
        guard startEpoch == epoch else { throw SyncFailure.accountChanged }
    }
}
