import Foundation

/// Turns what a user pastes or a link opens into the feed URL the library
/// stores, so that two spellings of one feed match.
public enum FeedURLNormalizer {
    /// Schemes that podcast links use for a feed that is served over HTTPS.
    static let podcastSchemes: Set<String> = ["feed", "itpc", "pcast", "podcast"]

    /// The normalized form of `url`:
    /// - a podcast scheme (`feed:`, `itpc:`, `pcast:`, `podcast:`) becomes `https:`,
    ///   and `feed:https://…` keeps the URL inside it;
    /// - the scheme and host are lowercased, and the default port is dropped;
    /// - the fragment is dropped.
    /// The path and query keep their case, because servers can tell them apart.
    public static func normalize(_ url: URL) throws -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased()
        else {
            throw LibraryError.invalidFeedURL(url.absoluteString)
        }

        if podcastSchemes.contains(scheme) {
            // `feed:https://example.com/rss` wraps a whole URL.
            if components.host == nil, let inner = URL(string: components.path), inner.scheme != nil {
                return try normalize(inner)
            }
            components.scheme = "https"
        } else if scheme == "http" || scheme == "https" {
            components.scheme = scheme
        } else {
            throw LibraryError.invalidFeedURL(url.absoluteString)
        }

        guard let host = components.host?.lowercased(), !host.isEmpty else {
            throw LibraryError.invalidFeedURL(url.absoluteString)
        }
        components.host = host
        if (components.scheme == "https" && components.port == 443) || (components.scheme == "http" && components.port == 80) {
            components.port = nil
        }
        components.fragment = nil
        if components.path.isEmpty {
            components.path = "/"
        }

        guard let normalized = components.url else {
            throw LibraryError.invalidFeedURL(url.absoluteString)
        }
        return normalized
    }

    /// Normalizes text the user typed. Text with no scheme is read as an
    /// HTTPS address.
    public static func normalize(_ text: String) throws -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else {
            throw LibraryError.invalidFeedURL(text)
        }
        let withScheme = trimmed.contains(":") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: withScheme) else {
            throw LibraryError.invalidFeedURL(text)
        }
        return try normalize(url)
    }
}
