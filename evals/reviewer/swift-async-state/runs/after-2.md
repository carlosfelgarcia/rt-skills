## Findings

### Outbox removal by note ID drops edits made during upload
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:192`
- **Score:** 10 (Blocking)
- **What:** `pushOutbox` removes sent changes by `noteID` after the `upload` await, so it also removes a newer edit that `enqueue(_:)` put in the outbox while the upload ran.
- **Why:** The user edits note N during a sync. `enqueue` runs at the `await retrying("upload")` suspension and puts the newer change in place of the older one (`outbox[index] = change`, line 134). When the upload returns, `outbox.removeAll { sent.contains($0.noteID) }` removes that newer change. `store.saveOutbox(outbox)` then saves the outbox without it, so the server never gets the edit. This is a Reentrancy data loss.
- **Fix:** Remove changes by change `id`, which `NoteChange.upsert`/`.delete` make new for each edit:
```diff
-            let sent = Set(batch.map(\.noteID))
-            outbox.removeAll { sent.contains($0.noteID) }
+            let sent = Set(batch.map(\.id))
+            outbox.removeAll { sent.contains($0.id) }
```

### Cursor saved before the page is applied
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:208`
- **Score:** 9 (Blocking)
- **What:** `pullChanges` sets `cursor` and calls `store.saveCursor(page.nextCursor)` before `downloadAttachments` and `store.apply`.
- **Why:** If an attachment download fails (no network, a 404, cancellation), or `ensureCurrent` throws at line 214, or `store.apply` throws, the saved cursor is already past a page that was never applied. The next `sync()` fetches from `nextCursor`, so the notes in that page never reach the device. Nothing recovers this.
- **Fix:** Move `cursor = page.nextCursor` and `try store.saveCursor(page.nextCursor)` to after `try store.apply(page.changes, attachmentData: downloaded)`.

### switchAccount keeps the old account's cursor
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:119`
- **Score:** 9 (Blocking)
- **What:** `switchAccount(to:)` clears the store with `store.removeAll()`, but it does not set the in-memory `cursor` to nil. `signOut()` does this at line 104.
- **Why:** The first `sync()` for the new account calls `fetchChanges(for: newAccount.id, since: <old account's cursor>)`. The new account's notes from before that date never download. `saveCursor` then stores the wrong cursor, so the gap stays after the app relaunches.
- **Fix:**
```diff
         account = newAccount
         outbox = []
+        cursor = nil
         activeUploads = []
```

### Failed attachment upload stays in activeUploads
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:254`
- **Score:** 8 (Blocking)
- **What:** `uploadAttachment` removes `attachment.id` from `activeUploads` only on success. A throw from `reserveUpload`, `put`, `ensureCurrent` or `store.markUploaded` leaves the ID in the set.
- **Why:** Say an upload fails because there is no network. Each later call for that attachment then hits `!activeUploads.contains(attachment.id)` at line 252 and returns at once with no error, so the file never uploads. `status.uploadingAttachments` also stays above zero. Only `signOut` or `switchAccount` clears the set.
- **Fix:** After `activeUploads.insert(attachment.id)`, add `defer { if epoch == startEpoch { activeUploads.remove(attachment.id); publish() } }`, and remove the two lines at the end of the function that do the same work.

### Unbounded parallel attachment downloads held in memory
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:229`
- **Score:** 4 (Should-fix)
- **What:** `downloadAttachments` starts one child task for each missing attachment in a page, with no limit. It keeps all the downloaded `Data` in one dictionary until `store.apply`.
- **Why:** A page with many large attachments sends that many requests at the same time and holds all their bytes in memory together. The type's doc says attachments can be large files, so this can cause memory pressure or termination.
- **Fix:** Limit the number of tasks in flight. For example, add a new child task only after `group.next()` returns once the count reaches N.

## Await tables

Entry points of `SyncCoordinator` that can run while a function is suspended: `signIn` (writes epoch, account, outbox, cursor, lastSyncedAt, phase), `signOut` (writes all state, `store.removeAll`), `switchAccount` (writes epoch, account, outbox, activeUploads, lastSyncedAt, phase; not cursor), `enqueue` (reads/writes outbox, `store.saveOutbox`), `pendingChange` (reads outbox), `sync`/`syncIfStale` (read phase, lastSyncedAt), `uploadAttachment` (reads/writes activeUploads), `status`/`statusUpdates` (read all status fields).

**SyncCoordinator.swift:sync()**
| `await` | Entry points that can run while suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `pushOutbox` (158) | `sync` reads `phase == .syncing` and returns, so it is safe. `switchAccount`/`signOut` set the phase to `.idle`/`.signedOut` and raise the epoch, so a new `sync` can start; the old one throws `accountChanged` and does not touch `phase` (line 165). `status` reads phase `.syncing`. | Throw: `phase = .failed(...)` if the epoch is the same. Recovered by the next `sync()`. Outbox partial state is covered under pushOutbox. |
| `pullChanges` (159) | Same as above. | Throw: `phase = .failed`; `cursor` may already be past an unapplied page (finding "Cursor saved before the page is applied"). No recovery. |

**SyncCoordinator.swift:syncIfStale(maxAge:)**
| `await` | Entry points that can run while suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `sync()` (179) | Same as `sync()`. | It writes no state of its own; `sync()` sets the state. |

**SyncCoordinator.swift:pushOutbox(for:epoch:)**
| `await` | Entry points that can run while suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retrying("upload")` (187) | `enqueue` puts a newer change for a note in `batch` in place of the older one; after the await, line 193 removes it by `noteID` (Reentrancy finding: data loss). `pendingChange`/`status` read `outbox`, which is still whole, so this is correct. `switchAccount`/`signOut` set `outbox = []`; then `ensureCurrent` throws, so this is safe. | Upload throws: `outbox` and the stored outbox are unchanged, and the next `sync()` sends them again (the server is idempotent). `saveOutbox` throws after the removal: the in-memory outbox is shorter than the stored one, and the next `saveOutbox` or a relaunch sends the changes again (idempotent). |

**SyncCoordinator.swift:pullChanges(for:epoch:)**
| `await` | Entry points that can run while suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retrying("fetchChanges")` (203) | `switchAccount` raises the epoch but keeps `cursor` (finding). `enqueue` writes the outbox; `store.apply` keeps newer local edits, so this is safe. | Throw: `cursor` is unchanged; the next `sync()` fetches again. Recovered. |
| `downloadAttachments` (213) | `cursor` and the stored cursor are already advanced; `switchAccount`/`signOut` can run. `switchAccount` keeps the advanced in-memory `cursor`. | Throw (download error, cancellation, `accountChanged`): `cursor` and the stored cursor point past a page that `store.apply` never got. No recovery (finding). |

**SyncCoordinator.swift:downloadAttachments(_:for:)**
| `await` | Entry points that can run while suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `withThrowingTaskGroup` / `for try await` (228, 238) | It writes no stored state; it returns a local dictionary. | Throw: the group cancels the other downloads. The caller's partial state is covered under pullChanges. |

**SyncCoordinator.swift:uploadAttachment(_:data:)**
| `await` | Entry points that can run while suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retrying("reserveUpload")` (257) | `uploadAttachment` for the same ID reads `activeUploads` and returns, which is correct. `switchAccount`/`signOut` clear `activeUploads` and raise the epoch. `status` reads `uploadingAttachments`. | Throw: `attachment.id` stays in `activeUploads`, and later calls return with no error. Recovered only by `signOut`/`switchAccount` (finding). |
| `retrying("put")` (261) | Same as above. | Throw: the same stuck `activeUploads` entry (finding). The reserved ticket is dropped; a new call reserves again. |

**SyncCoordinator.swift:retrying(_:_:)**
| `await` | Entry points that can run while suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `operation()`, `Task.sleep` | No stored state: it is `nonisolated` and reads only the `let` properties `maxAttempts`, `retryDelay` and `logger`. | It throws to the caller. `Task.sleep` throws `CancellationError` on cancellation. |
