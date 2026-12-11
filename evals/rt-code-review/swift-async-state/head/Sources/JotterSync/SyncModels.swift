import Foundation

/// A position in the server's change feed. The server returns the changes
/// made after `changedAfter`.
public struct SyncCursor: Codable, Sendable, Equatable {
    public var changedAfter: Date

    public init(changedAfter: Date) {
        self.changedAfter = changedAfter
    }
}

/// One note change from the server's change feed.
public struct RemoteChange: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case upsert
        case delete
    }

    public var noteID: Note.ID
    public var kind: Kind
    /// The note after the change. Nil for a delete.
    public var note: Note?
    public var attachments: [Attachment]
    public var changedAt: Date

    public init(
        noteID: Note.ID,
        kind: Kind,
        note: Note?,
        attachments: [Attachment] = [],
        changedAt: Date
    ) {
        self.noteID = noteID
        self.kind = kind
        self.note = note
        self.attachments = attachments
        self.changedAt = changedAt
    }
}

/// One page of the change feed.
public struct ChangePage: Codable, Sendable, Equatable {
    public var changes: [RemoteChange]
    /// The cursor to ask for the next page with.
    public var nextCursor: SyncCursor
    public var hasMore: Bool

    public init(changes: [RemoteChange], nextCursor: SyncCursor, hasMore: Bool) {
        self.changes = changes
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }
}

/// One local edit waiting in the outbox. It carries the whole note, so a
/// later edit to the same note can replace it.
public struct NoteChange: Identifiable, Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case upsert
        case delete
    }

    public let id: UUID
    public var noteID: Note.ID
    public var kind: Kind
    /// The note after the edit. Nil for a delete.
    public var note: Note?
    public var editedAt: Date

    public init(id: UUID = UUID(), noteID: Note.ID, kind: Kind, note: Note?, editedAt: Date) {
        self.id = id
        self.noteID = noteID
        self.kind = kind
        self.note = note
        self.editedAt = editedAt
    }

    public static func upsert(_ note: Note, at date: Date) -> NoteChange {
        NoteChange(noteID: note.id, kind: .upsert, note: note, editedAt: date)
    }

    public static func delete(_ noteID: Note.ID, at date: Date) -> NoteChange {
        NoteChange(noteID: noteID, kind: .delete, note: nil, editedAt: date)
    }
}

/// Where to send one attachment's bytes, and the URL they have once sent.
public struct UploadTicket: Codable, Sendable, Equatable {
    public var uploadURL: URL
    public var remoteURL: URL

    public init(uploadURL: URL, remoteURL: URL) {
        self.uploadURL = uploadURL
        self.remoteURL = remoteURL
    }
}

/// An HTTP response with a status code outside 200–299.
public struct HTTPStatusError: Error, Sendable, Equatable {
    public var statusCode: Int

    public init(statusCode: Int) {
        self.statusCode = statusCode
    }
}

/// Why a sync or an upload failed, in a form the UI can show.
public enum SyncFailure: Error, Sendable, Equatable {
    case signedOut
    case alreadySignedIn
    /// The account signed out or changed while the work ran.
    case accountChanged
    case offline
    case cancelled
    case server(statusCode: Int)
    case other(String)

    public init(_ error: any Error) {
        switch error {
        case let failure as SyncFailure:
            self = failure
        case is CancellationError:
            self = .cancelled
        case let error as URLError
            where error.code == .notConnectedToInternet || error.code == .networkConnectionLost:
            self = .offline
        case let error as HTTPStatusError:
            self = .server(statusCode: error.statusCode)
        default:
            self = .other(String(describing: error))
        }
    }
}
