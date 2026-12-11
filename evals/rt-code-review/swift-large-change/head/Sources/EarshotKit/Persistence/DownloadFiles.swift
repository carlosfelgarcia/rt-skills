import Foundation
import OSLog

/// The folder that holds downloaded episode audio. File work runs on this
/// actor, off the library's actor, because moving and removing large files
/// can take a while.
public actor DownloadFiles {
    public nonisolated let directory: URL
    private let logger = Logger(subsystem: "app.earshot", category: "files")

    public init(directory: URL) {
        self.directory = directory
    }

    /// The folder in Application Support. The system does not purge it, and
    /// it is left out of backups, because the files can be downloaded again.
    public static func standard() throws -> DownloadFiles {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return DownloadFiles(directory: support.appending(component: "Downloads", directoryHint: .isDirectory))
    }

    /// The name to store an episode's audio under. Episode IDs come from
    /// feeds, so only letters, digits, `-` and `_` are kept, and a hash keeps
    /// two IDs that clean to the same text apart.
    public nonisolated static func fileName(for episode: Episode) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = String(episode.id.rawValue.unicodeScalars.filter { allowed.contains($0) }.prefix(64))
        let hash = String(stableHash(episode.id.rawValue), radix: 36)
        return "\(cleaned)-\(hash).\(episode.enclosure.fileExtension)"
    }

    public nonisolated func url(for fileName: String) -> URL {
        directory.appending(component: fileName)
    }

    /// Moves a fetched file into the folder under `fileName`, in place of any
    /// file with that name.
    public func moveIn(_ location: URL, as fileName: String) throws {
        let fileManager = FileManager.default
        try prepareDirectory()
        let destination = url(for: fileName)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: location, to: destination)
    }

    /// Removes a fetched file that will not be kept.
    public func discard(_ location: URL) {
        removeIfPresent(location)
    }

    /// Removes the named files. A file that is already gone is skipped, and
    /// a file that cannot be removed is logged and skipped.
    public func remove(_ fileNames: [String]) {
        for name in fileNames {
            removeIfPresent(url(for: name))
        }
    }

    /// Removes every downloaded file.
    public func removeAll() {
        removeIfPresent(directory)
    }

    /// The bytes the folder holds, or nil when it cannot be read.
    public func totalByteCount() -> Int64? {
        let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys) else {
            return nil
        }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else {
                continue
            }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }

    private func prepareDirectory() throws {
        guard !FileManager.default.fileExists(atPath: directory.path) else {
            return
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
    }

    private func removeIfPresent(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            return
        } catch {
            logger.error("Could not remove a download: \(String(describing: error))")
        }
    }

    /// FNV-1a, so a name stays the same across launches. `hashValue` does not.
    private nonisolated static func stableHash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash
    }
}
