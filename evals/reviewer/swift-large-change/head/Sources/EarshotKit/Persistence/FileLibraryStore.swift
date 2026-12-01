import Foundation
import OSLog

/// `LibraryStore` as one JSON file per account, in Application Support.
///
/// A save writes a new file and then replaces the old one, so a crash during
/// a save leaves the last complete snapshot. A file that does not decode is
/// kept beside the new one, with a `.unreadable` suffix, for support to read.
public struct FileLibraryStore: LibraryStore {
    private let directory: URL
    private let logger = Logger(subsystem: "app.earshot", category: "store")

    public init(directory: URL) {
        self.directory = directory
    }

    /// The store in the app's Application Support folder.
    public static func standard() throws -> FileLibraryStore {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return FileLibraryStore(directory: support.appending(component: "Library", directoryHint: .isDirectory))
    }

    public func load(for account: Account.ID) throws -> LibrarySnapshot {
        let url = fileURL(for: account)
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return .empty
        }
        let version = try? JSONCoding.fileDecoder().decode(VersionProbe.self, from: data).version
        if let version, version > LibrarySnapshot.currentVersion {
            throw LibraryStoreError.unsupportedVersion(version)
        }
        do {
            return try JSONCoding.fileDecoder().decode(LibrarySnapshot.self, from: data)
        } catch {
            logger.error("The library file does not decode: \(String(describing: error))")
            try setAside(url)
            return .empty
        }
    }

    public func save(_ snapshot: LibrarySnapshot, for account: Account.ID) throws {
        let fileManager = FileManager.default
        let url = fileURL(for: account)
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONCoding.fileEncoder().encode(snapshot)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public func removeAll(for account: Account.ID) throws {
        do {
            try FileManager.default.removeItem(at: folder(for: account))
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }

    // MARK: - Paths

    /// Each account gets a folder named from its ID. The ID comes from the
    /// server, so it is encoded: it must not be able to name a path outside
    /// `directory`.
    func folder(for account: Account.ID) -> URL {
        let safeName = Data(account.rawValue.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return directory.appending(component: safeName, directoryHint: .isDirectory)
    }

    func fileURL(for account: Account.ID) -> URL {
        folder(for: account).appending(component: "library.json")
    }

    private func setAside(_ url: URL) throws {
        let fileManager = FileManager.default
        let aside = url.appendingPathExtension("unreadable")
        if fileManager.fileExists(atPath: aside.path) {
            try fileManager.removeItem(at: aside)
        }
        try fileManager.moveItem(at: url, to: aside)
    }

    private struct VersionProbe: Decodable {
        var version: Int
    }
}
