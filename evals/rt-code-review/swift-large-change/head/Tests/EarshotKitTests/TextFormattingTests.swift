import Foundation
import Testing
@testable import EarshotKit

struct TextFormattingTests {
    @Test(arguments: [
        (0.0, nil), (-5.0, nil), (20.0, "under 1 min"), (60.0, "1 min"),
        (2_700.0, "45 min"), (3_600.0, "1 h"), (3_930.0, "1 h 6 min"),
    ] as [(TimeInterval, String?)])
    func lengths(seconds: TimeInterval, expected: String?) {
        #expect(DurationText.length(seconds) == expected)
    }

    @Test func remainingText() {
        let position = PlaybackPosition(episodeID: Episode.ID("e1"), seconds: 600, isFinished: false, updatedAt: Sample.start)
        #expect(DurationText.remaining(position, duration: 1_800) == "20 min left")
        #expect(DurationText.remaining(nil, duration: 1_800) == "30 min")

        var finished = position
        finished.isFinished = true
        #expect(DurationText.remaining(finished, duration: 1_800) == "Played")
        #expect(DurationText.remaining(position, duration: 0) == nil)
    }

    @Test(arguments: [(0.0, "0:00"), (65.0, "1:05"), (3_729.0, "1:02:09"), (-3.0, "0:00"), (Double.infinity, "0:00")])
    func clock(seconds: TimeInterval, expected: String) {
        #expect(DurationText.clock(seconds) == expected)
    }

    @Test func byteFractionIsClamped() {
        #expect(ByteCountText.fraction(used: 50, limit: 100) == 0.5)
        #expect(ByteCountText.fraction(used: 500, limit: 100) == 1)
        #expect(ByteCountText.fraction(used: 1, limit: 0) == 1)
        #expect(ByteCountText.fraction(used: 0, limit: 0) == 0)
    }

    @Test func progressOfAPosition() {
        let position = PlaybackPosition(episodeID: Episode.ID("e1"), seconds: 450, isFinished: false, updatedAt: Sample.start)
        #expect(position.progress(of: 1_800) == 0.25)
        #expect(position.progress(of: 0) == 0)
        #expect(position.remaining(of: 1_800) == 1_350)
    }

    @Test func relativeDates() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let locale = Locale(identifier: "en_US")
        let now = Sample.start.addingTimeInterval(12 * 3_600)

        #expect(RelativeDateText.string(for: now.addingTimeInterval(-3_600), now: now, calendar: calendar, locale: locale) == "Today")
        #expect(RelativeDateText.string(for: now.addingTimeInterval(-86_400), now: now, calendar: calendar, locale: locale) == "Yesterday")
        #expect(RelativeDateText.lastUpdated(nil, now: now) == "Never updated")
        #expect(RelativeDateText.lastUpdated(now.addingTimeInterval(-10), now: now) == "Updated just now")
    }

    @Test func episodeFileExtension() {
        let m4a = Episode.Enclosure(url: URL(string: "https://cdn.example.com/a")!, mimeType: "audio/x-m4a")
        #expect(m4a.fileExtension == "m4a")
        let fromURL = Episode.Enclosure(url: URL(string: "https://cdn.example.com/a.OGG")!, mimeType: "audio/mpeg")
        #expect(fromURL.fileExtension == "ogg")
        let tooLong = Episode.Enclosure(url: URL(string: "https://cdn.example.com/a.download")!, mimeType: "audio/mpeg")
        #expect(tooLong.fileExtension == "mp3")
    }
}
