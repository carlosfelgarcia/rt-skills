import Foundation

public extension Hike {
    /// The distance as the log shows it, in the person's units, such as "12.3 km" or "7.6 mi".
    func distanceText(locale: Locale = .current) -> String {
        Measurement(value: distance, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road).locale(locale))
    }

    /// The hike as a line that `HikeImporter` reads back.
    var csvLine: String {
        let quotedName = "\"" + name.replacing("\"", with: "\"\"") + "\""
        return "\(quotedName),\(date.formatted(.iso8601)),\(distance),\(duration)"
    }
}
