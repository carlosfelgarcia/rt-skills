import Foundation
import Testing
@testable import JotterSync

@Suite struct NoteTests {
    @Test func noteRoundTripsThroughJSON() throws {
        let note = Note(
            title: "Groceries",
            body: "Eggs, flour",
            attachmentIDs: [UUID()],
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let data = try JSONEncoder().encode(note)
        let decoded = try JSONDecoder().decode(Note.self, from: data)
        #expect(decoded == note)
    }

    @Test func attachmentStartsWithNoRemoteURL() {
        let attachment = JotterSync.Attachment(noteID: UUID(), fileName: "photo.heic", byteCount: 2_048)
        #expect(attachment.remoteURL == nil)
    }

    @Test func deleteChangeCarriesNoNote() throws {
        let change = RemoteChange(
            noteID: UUID(),
            kind: .delete,
            note: nil,
            changedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let data = try JSONEncoder().encode(change)
        let decoded = try JSONDecoder().decode(RemoteChange.self, from: data)
        #expect(decoded.note == nil)
        #expect(decoded.kind == .delete)
    }
}
