import Foundation
import Observation
import OSLog

/// Saves the player's position into the library while an episode plays: every
/// `saveInterval` seconds of progress, on pause, and at the end.
@MainActor
@Observable
public final class PlaybackProgressRecorder {
    public private(set) var episodeID: Episode.ID?
    public private(set) var lastSavedSeconds: TimeInterval = 0

    private let library: LibraryController
    private let saveInterval: TimeInterval
    private let logger = Logger(subsystem: "app.earshot", category: "player")

    public init(library: LibraryController, saveInterval: TimeInterval = 15) {
        self.library = library
        self.saveInterval = max(1, saveInterval)
    }

    /// Starts recording for an episode that starts playing at `seconds`.
    public func begin(_ episodeID: Episode.ID, at seconds: TimeInterval) {
        self.episodeID = episodeID
        lastSavedSeconds = seconds
    }

    /// Call on each player time update. It saves when the position moved by
    /// `saveInterval` or more since the last save, in either direction.
    public func update(_ seconds: TimeInterval) async {
        guard let episodeID, abs(seconds - lastSavedSeconds) >= saveInterval else {
            return
        }
        lastSavedSeconds = seconds
        await save(seconds, for: episodeID)
    }

    /// Saves the position at once, as when the user pauses or seeks.
    public func pause(at seconds: TimeInterval) async {
        guard let episodeID else { return }
        lastSavedSeconds = seconds
        await save(seconds, for: episodeID)
    }

    /// The episode played to its end.
    public func finish() async {
        guard let episodeID else { return }
        self.episodeID = nil
        do {
            try await library.markPlayed(episodeID)
        } catch {
            logger.error("Could not mark an episode played: \(String(describing: error))")
        }
    }

    /// Sends the saved positions before the app is suspended.
    public func appWillResignActive() async {
        do {
            try await library.uploadPendingPositions()
        } catch {
            logger.notice("Positions stay pending: \(String(describing: error))")
        }
    }

    private func save(_ seconds: TimeInterval, for episodeID: Episode.ID) async {
        do {
            try await library.savePosition(seconds, for: episodeID)
        } catch {
            logger.error("Could not save a position: \(String(describing: error))")
        }
    }
}
