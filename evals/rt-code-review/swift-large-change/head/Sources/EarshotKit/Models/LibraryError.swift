import Foundation

/// A call to `LibraryController` that cannot be done.
public enum LibraryError: Error, Equatable, Sendable {
    /// No account is signed in, or the account signed out while the call ran.
    case signedOut
    case alreadySignedIn
    case notSubscribed(Podcast.ID)
    case unknownEpisode(Episode.ID)
    /// The feed answered, but not with a feed.
    case invalidFeed(URL)
    /// The URL is not one a feed can be read from.
    case invalidFeedURL(String)
    case invalidPosition
    /// The download does not fit under the storage limit, even after the
    /// played downloads are removed.
    case storageFull(needed: Int64, available: Int64)
}

extension LibraryError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .signedOut:
            return "Sign in to use your library."
        case .alreadySignedIn:
            return "An account is already signed in."
        case .notSubscribed:
            return "You are not subscribed to this podcast."
        case .unknownEpisode:
            return "This episode is no longer in your library."
        case .invalidFeed(let url):
            return "\(url.host() ?? url.absoluteString) did not return a podcast feed."
        case .invalidFeedURL(let text):
            return "\"\(text)\" is not a feed address."
        case .invalidPosition:
            return "The playback position is not valid."
        case .storageFull(let needed, let available):
            return "This episode needs \(ByteCountText.string(for: needed)), "
                + "and \(ByteCountText.string(for: max(0, available))) is free under your storage limit."
        }
    }
}
