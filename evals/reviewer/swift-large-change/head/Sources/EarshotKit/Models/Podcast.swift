import Foundation

/// A show as the server's directory describes it.
public struct Podcast: Identifiable, Hashable, Sendable, Codable {
    public typealias ID = Identifier<Podcast>

    public var id: ID
    public var title: String
    public var author: String
    public var artworkURL: URL?
    public var feedURL: URL

    public init(id: ID, title: String, author: String, artworkURL: URL?, feedURL: URL) {
        self.id = id
        self.title = title
        self.author = author
        self.artworkURL = artworkURL
        self.feedURL = feedURL
    }
}

extension Podcast {
    /// The title to show in lists: the feed's title, or the feed's host when
    /// the title is blank.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return feedURL.host() ?? feedURL.absoluteString
    }
}
