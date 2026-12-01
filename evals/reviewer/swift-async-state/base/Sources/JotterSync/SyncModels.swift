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
