import Foundation

/// Saves and loads each account's `LibrarySnapshot`. Calls are synchronous
/// and small: one JSON file per account.
public protocol LibraryStore: Sendable {
    /// The saved snapshot, or `.empty` when the account has none.
    func load(for account: Account.ID) throws -> LibrarySnapshot
    func save(_ snapshot: LibrarySnapshot, for account: Account.ID) throws
    /// Removes the account's snapshot. Removing one that does not exist is
    /// not an error.
    func removeAll(for account: Account.ID) throws
}

public enum LibraryStoreError: Error, Equatable, Sendable {
    /// The file is from a newer version of the app.
    case unsupportedVersion(Int)
}
