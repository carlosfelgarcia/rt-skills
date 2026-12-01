import Foundation

/// The Jotter sync API.
public protocol SyncClient: Sendable {
    /// One page of the account's change feed, starting after `cursor`, or
    /// from the start when `cursor` is nil.
    func fetchChanges(for account: Account.ID, since cursor: SyncCursor?) async throws -> ChangePage

    /// The bytes of one attachment.
    func download(_ attachment: Attachment.ID, for account: Account.ID) async throws -> Data

    /// Sends local edits. The server keeps, per note, the edit with the
    /// latest `editedAt`, so sending the same edit twice does no harm.
    func upload(_ changes: [NoteChange], for account: Account.ID) async throws

    /// Asks the server where to put an attachment's bytes.
    func reserveUpload(for attachment: Attachment, account: Account.ID) async throws -> UploadTicket

    /// Sends an attachment's bytes to a reserved place.
    func put(_ data: Data, to ticket: UploadTicket) async throws
}

/// The local database of the signed-in account.
///
/// Calls are synchronous and cheap: the database is on disk next to the app.
public protocol NoteStore: Sendable {
    func loadCursor() throws -> SyncCursor?
    func saveCursor(_ cursor: SyncCursor?) throws

    func loadOutbox() throws -> [NoteChange]
    func saveOutbox(_ changes: [NoteChange]) throws

    func hasData(for attachment: Attachment.ID) -> Bool

    /// Writes remote changes, with the bytes of their attachments. A note with
    /// a local edit newer than the remote change keeps the local edit.
    func apply(_ changes: [RemoteChange], attachmentData: [Attachment.ID: Data]) throws

    /// Records that an attachment's bytes are on the server at `remoteURL`.
    func markUploaded(_ attachment: Attachment.ID, remoteURL: URL) throws

    /// Deletes every note, attachment and saved sync value.
    func removeAll() throws
}
