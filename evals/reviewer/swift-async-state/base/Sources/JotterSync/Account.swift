import Foundation

/// A signed-in Jotter account.
public struct Account: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public var email: String

    public init(id: String, email: String) {
        self.id = id
        self.email = email
    }
}
