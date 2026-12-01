import Foundation
import Testing
@testable import EarshotKit

struct FeedURLNormalizerTests {
    @Test(arguments: [
        ("https://Feeds.Example.com/Show.xml", "https://feeds.example.com/Show.xml"),
        ("HTTPS://feeds.example.com:443/show.xml#top", "https://feeds.example.com/show.xml"),
        ("http://feeds.example.com:80/show", "http://feeds.example.com/show"),
        ("feed://feeds.example.com/show.xml", "https://feeds.example.com/show.xml"),
        ("itpc://feeds.example.com/show.xml?x=1", "https://feeds.example.com/show.xml?x=1"),
        ("feed:https://feeds.example.com/show.xml", "https://feeds.example.com/show.xml"),
        ("https://feeds.example.com", "https://feeds.example.com/"),
        ("https://feeds.example.com:8443/show", "https://feeds.example.com:8443/show"),
    ])
    func normalizesURLs(input: String, expected: String) throws {
        #expect(try FeedURLNormalizer.normalize(URL(string: input)!).absoluteString == expected)
    }

    @Test(arguments: ["mailto:a@example.com", "file:///etc/passwd", "https://", "ftp://example.com/feed"])
    func rejectsURLsThatAreNotFeeds(input: String) {
        #expect(throws: LibraryError.self) {
            try FeedURLNormalizer.normalize(URL(string: input)!)
        }
    }

    @Test func typedTextWithNoSchemeIsHTTPS() throws {
        #expect(try FeedURLNormalizer.normalize("  feeds.example.com/show.xml \n").absoluteString == "https://feeds.example.com/show.xml")
    }

    @Test(arguments: ["", "   ", "feeds example com"])
    func rejectsTextThatIsNotAnAddress(input: String) {
        #expect(throws: LibraryError.invalidFeedURL(input)) {
            try FeedURLNormalizer.normalize(input)
        }
    }
}
