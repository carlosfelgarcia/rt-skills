import Foundation
import Testing
@testable import EarshotKit

struct EpisodeTests {
    @Test func identifierEncodesAsABareString() throws {
        let id = Episode.ID("ep-42")
        let data = try JSONCoding.fileEncoder().encode([id])
        #expect(String(decoding: data, as: UTF8.self) == #"["ep-42"]"#)
        #expect(try JSONCoding.fileDecoder().decode([Episode.ID].self, from: data) == [id])
    }

    @Test func episodeRoundTripsThroughJSON() throws {
        let episode = Episode(
            id: Episode.ID("ep-1"),
            podcastID: Podcast.ID("pod-1"),
            title: "Pilot",
            summary: "The first one.",
            publishedAt: Date(timeIntervalSince1970: 1_700_000_000),
            duration: 1_800,
            enclosure: .init(url: URL(string: "https://cdn.example.com/ep-1.mp3")!, mimeType: "audio/mpeg")
        )
        let data = try JSONCoding.fileEncoder().encode(episode)
        #expect(try JSONCoding.fileDecoder().decode(Episode.self, from: data) == episode)
    }
}
