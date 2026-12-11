import Foundation

/// Byte counts as the storage screens show them, such as "1.2 GB".
public enum ByteCountText {
    public static func string(for bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.includesActualByteCount = false
        return formatter.string(fromByteCount: bytes)
    }

    /// "1.2 GB of 2 GB".
    public static func usage(used: Int64, limit: Int64) -> String {
        "\(string(for: max(0, used))) of \(string(for: limit))"
    }

    /// The share of `limit` used, from 0 to 1, for a progress bar.
    public static func fraction(used: Int64, limit: Int64) -> Double {
        guard limit > 0 else {
            return used > 0 ? 1 : 0
        }
        return min(1, max(0, Double(used) / Double(limit)))
    }
}
