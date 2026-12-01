import Foundation
import Observation

/// The storage settings: the download limit and whether played episodes are
/// removed.
@MainActor
@Observable
public final class StorageSettingsViewModel {
    public private(set) var limit: StorageLimit = .standard
    public private(set) var deletePlayedDownloads = false
    public private(set) var usedBytes: Int64 = 0
    public private(set) var isLoaded = false

    private let library: LibraryController

    public init(library: LibraryController) {
        self.library = library
    }

    public var options: [StorageLimit] {
        var options = StorageLimit.presets
        if !options.contains(limit) {
            options.append(limit)
            options.sort()
        }
        return options
    }

    public func load() async {
        let settings = await library.currentSettings()
        let status = await library.status
        limit = settings.storageLimit
        deletePlayedDownloads = settings.deletePlayedDownloads
        usedBytes = status.usedBytes
        isLoaded = true
    }

    public func select(_ newLimit: StorageLimit) async {
        limit = newLimit
        await library.setStorageLimit(newLimit)
        await load()
    }

    public func setDeletePlayedDownloads(_ enabled: Bool) async {
        deletePlayedDownloads = enabled
        await library.setDeletePlayedDownloads(enabled)
        await load()
    }

    public func title(for option: StorageLimit) -> String {
        ByteCountText.string(for: option.bytes)
    }

    /// A note under the picker when the downloads already take more than the
    /// limit.
    public var warning: String? {
        guard isLoaded, usedBytes > limit.bytes else {
            return nil
        }
        return "Downloads take \(ByteCountText.string(for: usedBytes)). "
            + "New downloads will remove played episodes to stay under \(ByteCountText.string(for: limit.bytes))."
    }
}
