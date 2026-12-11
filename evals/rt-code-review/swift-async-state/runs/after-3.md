### Upload removes newer edits that arrive during the upload
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:192`
- **Score:** 10 (Blocking)
- **What:** `pushOutbox` removes outbox entries by `noteID` after `await client.upload(batch, ...)` (line 187). During that suspension, `enqueue` (line 134) can replace a batch entry with a newer `NoteChange` for the same note, and line 193 then removes that newer change too.
- **Why:** The server never gets the user's latest edit (or a delete), and the saved outbox no longer has it, so the edit is lost.
- **Fix:** Remove only the changes that were sent, by their own `id`.
```diff
-            let sent = Set(batch.map(\.noteID))
-            outbox.removeAll { sent.contains($0.noteID) }
+            let sent = Set(batch.map(\.id))
+            outbox.removeAll { sent.contains($0.id) }
```

### Cursor is saved before the page is applied
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:208`
- **Score:** 9 (Blocking)
- **What:** `pullChanges` sets `cursor` and calls `store.saveCursor(page.nextCursor)` (lines 208–209) before `await downloadAttachments` (line 213) and `store.apply` (line 216). If a download fails (offline, a 404) or `apply` throws, the saved cursor is already past changes that were never applied.
- **Why:** The next `sync()` asks for changes after the new cursor, so that page's notes never reach the local store. Nothing recovers them.
- **Fix:** Advance the cursor only after the page is applied.
```diff
-            cursor = page.nextCursor
-            try store.saveCursor(page.nextCursor)
-
             let missing = Set(page.changes.flatMap(\.attachments).map(\.id))
                 .filter { !store.hasData(for: $0) }
             let downloaded = try await downloadAttachments(missing, for: account)
             try ensureCurrent(startEpoch)
 
             try store.apply(page.changes, attachmentData: downloaded)
+            cursor = page.nextCursor
+            try store.saveCursor(page.nextCursor)
```

### switchAccount keeps the old account's cursor
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:119`
- **Score:** 8 (Blocking)
- **What:** `switchAccount(to:)` calls `store.removeAll()` and resets `outbox`, `activeUploads` and `lastSyncedAt`, but it does not reset `cursor`. `signOut()` does reset it (line 105).
- **Why:** The new account's first `sync()` sends the old account's cursor to `fetchChanges` (line 204), so every change of the new account from before that date never downloads.
- **Fix:** Reset the cursor with the other per-account state.
```diff
         account = newAccount
         outbox = []
+        cursor = nil
         activeUploads = []
```

### A failed attachment upload blocks every later upload of it
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:254`
- **Score:** 8 (Blocking)
- **What:** `uploadAttachment` puts the id into `activeUploads` (line 254) and removes it only on success (line 267). When `reserveUpload` or `put` throws (for example, offline after the retries), the id stays in the set.
- **Why:** Each later call for that attachment hits the guard at line 252 and returns at once with no error, so the file never uploads and `status.uploadingAttachments` stays too high until the user signs out or switches account. Signing out deletes the local file.
- **Fix:** Remove the id on every exit while the epoch is the same.
```diff
         let startEpoch = epoch
         activeUploads.insert(attachment.id)
         publish()
+        defer {
+            if startEpoch == epoch {
+                activeUploads.remove(attachment.id)
+                publish()
+            }
+        }
 ...
         try store.markUploaded(attachment.id, remoteURL: ticket.remoteURL)
-        activeUploads.remove(attachment.id)
-        publish()
```

## Await tables

**Sources/JotterSync/SyncCoordinator.swift:sync()**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await pushOutbox(...)` (line 158) | `sync`/`syncIfStale` read `phase == .syncing` and return at once. `status`/`statusUpdates` read `phase`. `enqueue` writes `outbox` (see the pushOutbox table). `signOut`/`switchAccount` bump `epoch`, reset state and set `phase` to `.signedOut`/`.idle`, so a new `sync` can start. The old one stops at its next `ensureCurrent`, and its catch leaves `phase` alone because `startEpoch != epoch`. | Throws: `phase` becomes `.failed(...)` when the epoch is the same, `lastSyncedAt` does not change, and the outbox state is as in the pushOutbox table. The next `sync()` recovers. |
| `try await pullChanges(...)` (line 159) | Same as above. `switchAccount` does not reset `cursor` (finding). | Throws: `phase` becomes `.failed(...)`. The cursor can be saved past a page that was not applied, and no call recovers it (finding). |

**Sources/JotterSync/SyncCoordinator.swift:syncIfStale(maxAge:)**

No stored state of its own. It reads `lastSyncedAt` and then calls `sync()`, so see that table.

**Sources/JotterSync/SyncCoordinator.swift:pushOutbox(for:epoch:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await retrying("upload") { client.upload(batch, ...) }` (line 187) | `enqueue` writes `outbox`: it replaces an entry of `batch` with a newer change for the same `noteID`, or appends one. Line 193 then removes the replaced newer change by `noteID` (Reentrancy finding, data loss). `pendingChange`/`status` read `outbox`, which still holds the batch, so that is correct. `signOut`/`switchAccount` reset `outbox` and `epoch`, and `ensureCurrent` at line 190 then throws. | Upload throws: `outbox` and the saved outbox stay the same, and the next `sync()` recovers. `ensureCurrent` throws: the new account's state is clean. `saveOutbox` throws after the removal at line 193: memory is ahead of disk. The next `saveOutbox` recovers it, or the next sign-in sends the changes again, which the server accepts. |

**Sources/JotterSync/SyncCoordinator.swift:pullChanges(for:epoch:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await retrying("fetchChanges") {...}` (line 203) | `signOut` sets `cursor = nil` and bumps `epoch`. `switchAccount` bumps `epoch` but keeps `cursor` (finding). `enqueue`/`status` do not read `cursor`. | Fetch throws: `cursor` and the saved cursor stay the same, and the next `sync()` recovers. |
| `try await downloadAttachments(...)` (line 213) | `status` reads `phase`/`outbox`. `signOut`/`switchAccount` call `store.removeAll()` and bump `epoch`, and line 214 then throws. | Download throws, or `store.apply` at line 216 throws: `cursor` and the saved cursor are already at `page.nextCursor`, but the page is not applied. No call recovers it (finding). |

**Sources/JotterSync/SyncCoordinator.swift:downloadAttachments(_:for:)**

No stored state. It only returns the downloaded bytes.

**Sources/JotterSync/SyncCoordinator.swift:uploadAttachment(_:data:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await retrying("reserveUpload") {...}` (line 257) | `uploadAttachment` for the same id reads `activeUploads` and returns at once, which is correct while this call runs. `status` reads `activeUploads.count`. `signOut`/`switchAccount` clear `activeUploads` and bump `epoch`, and line 260 then throws. | Throws: `activeUploads` keeps the id, and only `signOut`/`switchAccount` clear it, so later calls return at once with no error (finding). |
| `try await retrying("put") {...}` (line 261) | Same as above. | Same as above: the id stays in `activeUploads` with no recovery (finding). |

**Sources/JotterSync/SyncCoordinator.swift:retrying(_:_:)**

No stored state. It is `nonisolated` and reads only `let` properties.
