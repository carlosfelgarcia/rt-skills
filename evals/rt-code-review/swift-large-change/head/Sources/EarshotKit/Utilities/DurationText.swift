import Foundation

/// Episode lengths and times left, as lists and the player show them.
public enum DurationText {
    /// "1 h 5 min", "42 min", or "under 1 min". An unknown length (0 or
    /// less) gives nil, so the row shows nothing.
    public static func length(_ seconds: TimeInterval) -> String? {
        guard seconds.isFinite, seconds > 0 else {
            return nil
        }
        let totalMinutes = Int((seconds / 60).rounded())
        if totalMinutes < 1 {
            return "under 1 min"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        switch (hours, minutes) {
        case (0, _): return "\(minutes) min"
        case (_, 0): return "\(hours) h"
        default: return "\(hours) h \(minutes) min"
        }
    }

    /// "12 min left", or "Played" for a finished episode.
    public static func remaining(_ position: PlaybackPosition?, duration: TimeInterval) -> String? {
        guard let position else {
            return length(duration)
        }
        if position.isFinished {
            return "Played"
        }
        guard let left = position.remaining(of: duration), let text = length(left) else {
            return nil
        }
        return "\(text) left"
    }

    /// A player clock: "4:05" or "1:02:09". Negative values clamp to 0.
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = seconds.isFinite ? max(0, Int(seconds)) : 0
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}
