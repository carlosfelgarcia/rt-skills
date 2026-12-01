import Foundation

/// A signed-in listener. The server keys subscriptions and playback positions
/// by `id`.
public struct Account: Identifiable, Hashable, Sendable, Codable {
    public typealias ID = Identifier<Account>

    public var id: ID
    public var displayName: String

    public init(id: ID, displayName: String) {
        self.id = id
        self.displayName = displayName
    }
}
