import Foundation

/// One recorded hike.
public struct Hike: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var date: Date
    /// In meters.
    public var distance: Double
    public var duration: TimeInterval
    public let track: [TrackPoint]
    /// The meters climbed along `track`.
    public let elevationGain: Double

    public init(
        id: UUID = UUID(),
        name: String,
        date: Date,
        distance: Double,
        duration: TimeInterval,
        track: [TrackPoint] = []
    ) {
        self.id = id
        self.name = name
        self.date = date
        self.distance = distance
        self.duration = duration
        self.track = track
        self.elevationGain = zip(track, track.dropFirst())
            .reduce(0) { $0 + max(0, $1.1.altitude - $1.0.altitude) }
    }
}
