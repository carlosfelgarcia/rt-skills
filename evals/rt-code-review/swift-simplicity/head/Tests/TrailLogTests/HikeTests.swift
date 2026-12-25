import Foundation
import Testing
@testable import TrailLog

struct HikeTests {
    @Test func addsUpOnlyTheClimbs() {
        let track = [100.0, 150, 120, 180].map { TrackPoint(latitude: 0, longitude: 0, altitude: $0) }
        let hike = Hike(name: "Ridge", date: .distantPast, distance: 1, duration: 1, track: track)
        #expect(hike.elevationGain == 110)
    }

    @Test func showsTheDistanceInTheUnitsOfTheRegion() {
        let hike = Hike(name: "Ridge", date: .distantPast, distance: 12_000, duration: 1)
        #expect(hike.distanceText(locale: Locale(identifier: "en_GB")).contains("mi"))
        #expect(hike.distanceText(locale: Locale(identifier: "de_DE")) == "12 km")
    }

    @Test func readsBackItsOwnLine() throws {
        let hike = Hike(name: "Bear, \"Old\" Lake", date: Date(timeIntervalSince1970: 1_000), distance: 1_234.5, duration: 60)
        let read = try #require(try HikeImporter.hikes(fromCSV: "name,date,meters,seconds\n" + hike.csvLine).first)
        #expect(read.name == hike.name)
        #expect(read.date == hike.date)
        #expect(read.distance == 1_234.5)
        #expect(read.duration == 60)
    }

    @Test(arguments: [
        ("Ridge,1970-01-01T00:00:00Z,5", HikeImportError.wrongFieldCount(line: 2)),
        (",1970-01-01T00:00:00Z,5,6", .invalidField(name: "name", line: 2)),
        ("Ridge,yesterday,5,6", .invalidField(name: "date", line: 2)),
        ("Ridge,1970-01-01T00:00:00Z,far,6", .invalidField(name: "meters", line: 2)),
        ("Ridge,1970-01-01T00:00:00Z,5,long", .invalidField(name: "seconds", line: 2)),
    ])
    func namesTheLineItCannotRead(line: String, error: HikeImportError) {
        #expect(throws: error) { try HikeImporter.hikes(fromCSV: "name,date,meters,seconds\n" + line) }
    }

    @Test func theFormNamesItsFirstProblem() {
        var form = HikeForm()
        #expect(form.problem == "Enter a name.")
        form.name = "Ridge"
        #expect(form.problem == "Enter the distance.")
        form.distance = 201
        #expect(form.problem == "A hike can be up to 200 km.")
        form.distance = 200
        #expect(form.problem == "Enter how long the hike took.")
        form.duration = 45
        #expect(form.problem == nil)
    }

    @Test func theFileStoreReadsBackWhatItSaved() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = FileHikeStore(url: url)
        #expect(try store.load() == [])
        let hike = Hike(name: "Ridge", date: Date(timeIntervalSince1970: 1_000), distance: 5, duration: 6)
        try store.save([hike])
        #expect(try store.load() == [hike])
    }
}
