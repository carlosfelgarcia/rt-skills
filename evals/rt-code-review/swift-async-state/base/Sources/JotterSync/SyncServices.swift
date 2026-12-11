import Foundation

/// The Jotter sync API.
public protocol SyncClient: Sendable {
    /// One page of the account's change feed, starting after `cursor`, or
    /// from the start when `cursor` is nil.
    func fetchChanges(for account: Account.ID, since cursor: SyncCursor?) async throws -> ChangePage

    /// The bytes of one attachment.
    func download(_ attachment: Attachment.ID, for account: Account.ID) async throws -> Data
}

/// The local database of the signed-in account.
///
/// Calls are synchronous and cheap: the database is on disk next to the app.
public protocol NoteStore: Sendable {
    func loadCursor() throws -> SyncCursor?
    func saveCursor(_ cursor: SyncCursor?) throws

    func hasData(for attachment: Attachment.ID) -> Bool

    /// Writes remote changes, with the bytes of their attachments. A note with
    /// a local edit newer than the remote change keeps the local edit.
    func apply(_ changes: [RemoteChange], attachmentData: [Attachment.ID: Data]) throws

    /// Deletes every note, attachment and saved sync value.
    func removeAll() throws
}
