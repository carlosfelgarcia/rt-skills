import Foundation
import Synchronization
@testable import EarshotKit

final class InMemoryLibraryStore: LibraryStore {
    private struct State {
        var snapshots: [Account.ID: LibrarySnapshot] = [:]
        var saveCount = 0
    }

    private let state = Mutex(State())

    init(_ snapshots: [Account.ID: LibrarySnapshot] = [:]) {
        state.withLock { $0.snapshots = snapshots }
    }

    var saveCount: Int { state.withLock { $0.saveCount } }

    func snapshot(for account: Account.ID) -> LibrarySnapshot? {
        state.withLock { $0.snapshots[account] }
    }

    func load(for account: Account.ID) throws -> LibrarySnapshot {
        state.withLock { $0.snapshots[account] ?? .empty }
    }

    func save(_ snapshot: LibrarySnapshot, for account: Account.ID) throws {
        state.withLock {
            $0.snapshots[account] = snapshot
            $0.saveCount += 1
        }
    }

    func removeAll(for account: Account.ID) throws {
        state.withLock { _ = $0.snapshots.removeValue(forKey: account) }
    }
}
