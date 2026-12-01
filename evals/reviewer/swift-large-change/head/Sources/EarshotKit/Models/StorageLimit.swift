import Foundation

/// The most bytes that downloaded episodes may take on the device.
public struct StorageLimit: Hashable, Comparable, Sendable, Codable {
    public var bytes: Int64

    public init(bytes: Int64) {
        self.bytes = max(0, bytes)
    }

    public static func gigabytes(_ count: Double) -> StorageLimit {
        StorageLimit(bytes: Int64(count * 1_000_000_000))
    }

    /// The choices the settings screen offers.
    public static let presets: [StorageLimit] = [
        .gigabytes(0.5), .gigabytes(1), .gigabytes(2), .gigabytes(5), .gigabytes(10),
    ]

    public static let standard = StorageLimit.gigabytes(2)

    public static func < (lhs: StorageLimit, rhs: StorageLimit) -> Bool {
        lhs.bytes < rhs.bytes
    }
}

/// The library settings the user picks. They belong to the account, so they
/// are saved with its library.
public struct LibrarySettings: Hashable, Sendable, Codable {
    public var storageLimit: StorageLimit
    /// Remove an episode's download when it is marked as played.
    public var deletePlayedDownloads: Bool

    public init(storageLimit: StorageLimit = .standard, deletePlayedDownloads: Bool = false) {
        self.storageLimit = storageLimit
        self.deletePlayedDownloads = deletePlayedDownloads
    }

    public static let standard = LibrarySettings()
}
