import Testing
@testable import TrailLog

struct CSVLineTests {
    @Test func splitsAtCommas() {
        #expect(CSVLine.fields(of: "a,,b") == ["a", "", "b"])
    }

    @Test func keepsCommasAndQuotesInsideAQuotedField() {
        #expect(CSVLine.fields(of: "\"Bear, \"\"Old\"\" Lake\",12") == ["Bear, \"Old\" Lake", "12"])
    }
}
