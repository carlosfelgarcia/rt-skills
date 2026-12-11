import Foundation

/// One note, as the app shows it and the server stores it.
public struct Note: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var title: String
    public var body: String
    public var attachmentIDs: [Attachment.ID]
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        body: String = "",
        attachmentIDs: [Attachment.ID] = [],
        updatedAt: Date
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.attachmentIDs = attachmentIDs
        self.updatedAt = updatedAt
    }
}

/// A file attached to a note. `remoteURL` is nil until the file is on the server.
public struct Attachment: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public var noteID: Note.ID
    public var fileName: String
    public var byteCount: Int
    public var remoteURL: URL?

    public init(
        id: UUID = UUID(),
        noteID: Note.ID,
        fileName: String,
        byteCount: Int,
        remoteURL: URL? = nil
    ) {
        self.id = id
        self.noteID = noteID
        self.fileName = fileName
        self.byteCount = byteCount
        self.remoteURL = remoteURL
    }
}
