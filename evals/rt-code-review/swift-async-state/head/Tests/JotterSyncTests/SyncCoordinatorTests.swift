import Foundation
import Synchronization
import Testing
@testable import JotterSync

typealias Attachment = JotterSync.Attachment

@Suite struct SyncCoordinatorTests {
    let account = Account(id: "acct-1", email: "ana@example.com")

    @Test func secondEditToSameNoteReplacesTheFirst() async throws {
        let store = InMemoryStore()
        let coordinator = SyncCoordinator(client: FakeClient(), store: store, now: { .t(0) })
        try await coordinator.signIn(account)

        var note = Note(title: "Draft", updatedAt: .t(0))
        try await coordinator.enqueue(.upsert(note, at: .t(1)))
        note.title = "Final"
        try await coordinator.enqueue(.upsert(note, at: .t(2)))

        #expect(await coordinator.status.pendingChanges == 1)
        #expect(store.outbox.map(\.note?.title) == ["Final"])
    }

    @Test func syncUploadsTheOutboxInBatches() async throws {
        let store = InMemoryStore()
        let client = FakeClient()
        let coordinator = SyncCoordinator(client: client, store: store, batchSize: 2, now: { .t(0) })
        try await coordinator.signIn(account)

        for index in 0..<5 {
            let note = Note(title: "Note \(index)", updatedAt: .t(0))
            try await coordinator.enqueue(.upsert(note, at: .t(index)))
        }
        try await coordinator.sync()

        #expect(await client.uploads.map(\.count) == [2, 2, 1])
        #expect(await coordinator.status.pendingChanges == 0)
        #expect(store.outbox.isEmpty)
    }

    @Test func syncAppliesEveryPageAndSavesTheLastCursor() async throws {
        let first = Note(title: "From the web", updatedAt: .t(10))
        let second = Note(title: "From the tablet", updatedAt: .t(20))
        let client = FakeClient(pages: [
            ChangePage(
                changes: [RemoteChange(noteID: first.id, kind: .upsert, note: first, changedAt: .t(10))],
                nextCursor: SyncCursor(changedAfter: .t(10)),
                hasMore: true
            ),
            ChangePage(
                changes: [RemoteChange(noteID: second.id, kind: .upsert, note: second, changedAt: .t(20))],
                nextCursor: SyncCursor(changedAfter: .t(20)),
                hasMore: false
            ),
        ])
        let store = InMemoryStore()
        let coordinator = SyncCoordinator(client: client, store: store, now: { .t(30) })
        try await coordinator.signIn(account)

        try await coordinator.sync()

        #expect(store.notes.keys.sorted() == [first.id, second.id].sorted())
        #expect(store.cursor == SyncCursor(changedAfter: .t(20)))
        #expect(await client.fetchCursors == [nil, SyncCursor(changedAfter: .t(10))])
        #expect(await coordinator.status.lastSyncedAt == .t(30))
    }

    @Test func syncDownloadsMissingAttachments() async throws {
        let note = Note(title: "Receipt", updatedAt: .t(10))
        let attachment = Attachment(noteID: note.id, fileName: "receipt.pdf", byteCount: 3)
        let client = FakeClient(pages: [
            ChangePage(
                changes: [RemoteChange(
                    noteID: note.id, kind: .upsert, note: note,
                    attachments: [attachment], changedAt: .t(10)
                )],
                nextCursor: SyncCursor(changedAfter: .t(10)),
                hasMore: false
            ),
        ])
        await client.setAttachmentData(Data([1, 2, 3]), for: attachment.id)
        let store = InMemoryStore()
        let coordinator = SyncCoordinator(client: client, store: store, now: { .t(30) })
        try await coordinator.signIn(account)

        try await coordinator.sync()

        #expect(store.hasData(for: attachment.id))
    }

    @Test func signOutDeletesLocalData() async throws {
        let store = InMemoryStore()
        let coordinator = SyncCoordinator(client: FakeClient(), store: store, now: { .t(0) })
        try await coordinator.signIn(account)
        try await coordinator.enqueue(.upsert(Note(title: "Secret", updatedAt: .t(0)), at: .t(1)))

        try await coordinator.signOut()

        let status = await coordinator.status
        #expect(status.phase == .signedOut)
        #expect(status.pendingChanges == 0)
        #expect(store.outbox.isEmpty)
    }

    @Test func uploadAttachmentRecordsTheRemoteURL() async throws {
        let store = InMemoryStore()
        let coordinator = SyncCoordinator(client: FakeClient(), store: store, now: { .t(0) })
        try await coordinator.signIn(account)
        let attachment = Attachment(noteID: UUID(), fileName: "photo.heic", byteCount: 4)

        try await coordinator.uploadAttachment(attachment, data: Data([1, 2, 3, 4]))

        #expect(store.uploaded[attachment.id] == FakeClient.remoteURL(for: attachment.id))
        #expect(await coordinator.status.uploadingAttachments == 0)
    }

    @Test func syncWhenSignedOutThrows() async {
        let coordinator = SyncCoordinator(client: FakeClient(), store: InMemoryStore())
        await #expect(throws: SyncFailure.signedOut) {
            try await coordinator.sync()
        }
    }
}

// MARK: - Fakes

actor FakeClient: SyncClient {
    private var pages: [ChangePage]
    private var attachmentData: [Attachment.ID: Data] = [:]
    private(set) var uploads: [[NoteChange]] = []
    private(set) var fetchCursors: [SyncCursor?] = []

    init(pages: [ChangePage] = []) {
        self.pages = pages
    }

    static func remoteURL(for id: Attachment.ID) -> URL {
        URL(string: "https://files.example.com/\(id.uuidString)")!
    }

    func setAttachmentData(_ data: Data, for id: Attachment.ID) {
        attachmentData[id] = data
    }

    func fetchChanges(for account: Account.ID, since cursor: SyncCursor?) async throws -> ChangePage {
        fetchCursors.append(cursor)
        guard !pages.isEmpty else {
            return ChangePage(changes: [], nextCursor: cursor ?? SyncCursor(changedAfter: .t(0)), hasMore: false)
        }
        return pages.removeFirst()
    }

    func download(_ attachment: Attachment.ID, for account: Account.ID) async throws -> Data {
        guard let data = attachmentData[attachment] else { throw HTTPStatusError(statusCode: 404) }
        return data
    }

    func upload(_ changes: [NoteChange], for account: Account.ID) async throws {
        uploads.append(changes)
    }

    func reserveUpload(for attachment: Attachment, account: Account.ID) async throws -> UploadTicket {
        UploadTicket(
            uploadURL: URL(string: "https://upload.example.com/\(attachment.id.uuidString)")!,
            remoteURL: Self.remoteURL(for: attachment.id)
        )
    }

    func put(_ data: Data, to ticket: UploadTicket) async throws {}
}

final class InMemoryStore: NoteStore {
    private struct State {
        var cursor: SyncCursor?
        var outbox: [NoteChange] = []
        var notes: [Note.ID: Note] = [:]
        var attachmentData: [Attachment.ID: Data] = [:]
        var uploaded: [Attachment.ID: URL] = [:]
    }

    private let state = Mutex(State())

    var cursor: SyncCursor? { state.withLock { $0.cursor } }
    var outbox: [NoteChange] { state.withLock { $0.outbox } }
    var notes: [Note.ID: Note] { state.withLock { $0.notes } }
    var uploaded: [Attachment.ID: URL] { state.withLock { $0.uploaded } }

    func loadCursor() throws -> SyncCursor? { cursor }
    func saveCursor(_ cursor: SyncCursor?) throws { state.withLock { $0.cursor = cursor } }

    func loadOutbox() throws -> [NoteChange] { outbox }
    func saveOutbox(_ changes: [NoteChange]) throws { state.withLock { $0.outbox = changes } }

    func hasData(for attachment: Attachment.ID) -> Bool {
        state.withLock { $0.attachmentData[attachment] != nil }
    }

    func apply(_ changes: [RemoteChange], attachmentData: [Attachment.ID: Data]) throws {
        state.withLock { state in
            for change in changes {
                switch change.kind {
                case .upsert: state.notes[change.noteID] = change.note
                case .delete: state.notes[change.noteID] = nil
                }
            }
            state.attachmentData.merge(attachmentData) { _, new in new }
        }
    }

    func markUploaded(_ attachment: Attachment.ID, remoteURL: URL) throws {
        state.withLock { $0.uploaded[attachment] = remoteURL }
    }

    func removeAll() throws {
        state.withLock { $0 = State() }
    }
}

extension Date {
    static func t(_ seconds: Int) -> Date {
        Date(timeIntervalSince1970: 1_700_000_000 + TimeInterval(seconds))
    }
}
