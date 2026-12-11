## Findings

### Outbox removal deletes edits made during upload
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:192`
- **Score:** 10 (Blocking)
- **What:** `pushOutbox` takes `batch` before `await retrying("upload")`, then after the await removes outbox entries by `noteID` (`let sent = Set(batch.map(\.noteID)); outbox.removeAll { sent.contains($0.noteID) }`). If `enqueue` (line 133–134) replaced one of those entries with a newer edit during the await, that newer edit is removed and saved to disk, but it was never uploaded.
- **Why:** The server keeps the older edit. `store.apply` keeps the newer edit only on this device ("A note with a local edit newer than the remote change keeps the local edit"), and nothing will upload it again. When the user signs out, `removeAll()` deletes the device copy, so the edit is lost. Editing a note while a sync runs is a common path.
- **Fix:** Remove only the changes that were sent, by their change `id`.
```diff
-            let sent = Set(batch.map(\.noteID))
-            outbox.removeAll { sent.contains($0.noteID) }
+            let sent = Set(batch.map(\.id))
+            outbox.removeAll { sent.contains($0.id) }
```

### switchAccount keeps the old account's cursor
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:121`
- **Score:** 9 (Blocking)
- **What:** `switchAccount(to:)` deletes the stored cursor with `store.removeAll()` but does not set the in-memory `cursor` to nil (`signOut` does, at line 105). The first pull for the new account then calls `fetchChanges(for: account.id, since: cursor)` (line 203–204) with the old account's cursor, and line 209 saves the result.
- **Why:** The new account never downloads its changes from before the old account's `changedAfter` date. The wrong cursor is saved to disk, so restarting the app does not fix it. This happens on every account switch.
- **Fix:**
```diff
         epoch += 1
         account = newAccount
         outbox = []
+        cursor = nil
         activeUploads = []
```

### Cursor advances before the page is applied
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:208`
- **Score:** 8 (Blocking)
- **What:** `pullChanges` sets `cursor = page.nextCursor` and calls `store.saveCursor(page.nextCursor)` before `await downloadAttachments(...)` and `store.apply(...)`. If a download fails after its retries, if the task is cancelled, or if `apply` throws, the cursor is already past a page that was never applied.
- **Why:** The next `sync()` fetches from the new cursor, so this device never gets that page's note changes. Nothing recovers them. The error is shown once as `.failed`, and after that the data is silently missing. Losing the network during a sync is enough to cause this.
- **Fix:** Advance the cursor only after the page is applied.
```diff
-            cursor = page.nextCursor
-            try store.saveCursor(page.nextCursor)
-
             let missing = Set(page.changes.flatMap(\.attachments).map(\.id))
@@
             try store.apply(page.changes, attachmentData: downloaded)
+            try store.saveCursor(page.nextCursor)
+            cursor = page.nextCursor
```

### Failed attachment upload stays in activeUploads
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:266`
- **Score:** 8 (Blocking)
- **What:** `uploadAttachment` removes `attachment.id` from `activeUploads` only on the success path. If `reserveUpload`, `put` or `markUploaded` throws, the id stays in the set.
- **Why:** Every later `uploadAttachment` call for that attachment returns at once at line 252 ("already uploading") and gives no error. `status.uploadingAttachments` stays above zero. The bytes never reach the server until the user signs out or switches accounts, and both of those delete the local data. A failed upload of a large file is a common case.
- **Fix:**
```diff
         activeUploads.insert(attachment.id)
         publish()
+        defer {
+            if epoch == startEpoch {
+                activeUploads.remove(attachment.id)
+                publish()
+            }
+        }
@@
         try store.markUploaded(attachment.id, remoteURL: ticket.remoteURL)
-        activeUploads.remove(attachment.id)
-        publish()
     }
```

### Page downloads all attachments at once into memory
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:228`
- **Score:** 5 (Should-fix)
- **What:** `downloadAttachments` starts one child task for each missing attachment in a page, with no limit. It holds all their `Data` in one dictionary until `store.apply` runs.
- **Why:** If a page has many large attachments (photos, PDFs), there are that many network requests at once and the total memory can go past the iOS memory limit. Then the system ends the app in the middle of a sync.
- **Fix:** Limit how many downloads run at once (for example, add a new child task only after one finishes, with at most 4 running). Or apply the attachment bytes to the store as each download finishes, so the whole page is not kept in memory.

## Await tables

**Sources/JotterSync/SyncCoordinator.swift:sync()**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await pushOutbox(for:epoch:)` (158) | `enqueue` writes `outbox`, and `pushOutbox` reads it again after its await (finding 1). `signOut` / `switchAccount` increase `epoch` and reset `outbox`, `phase`, `activeUploads`. `sync` / `syncIfStale` read `phase == .syncing` and return. `status` / `statusUpdates` read `phase = .syncing` and `outbox.count`. `uploadAttachment` reads `activeUploads`. | `phase` becomes `.failed` if the epoch is the same, and is left alone if not. `outbox` keeps the batches that were not sent, and it is saved after each sent batch. `lastSyncedAt` does not change. Recovery: the next `sync()`. |
| `try await pullChanges(for:epoch:)` (159) | Same as above. `enqueue` adds changes that this sync does not upload, and they wait for the next sync. | `phase` becomes `.failed`. `cursor` (in memory and on disk) can be past a page that was not applied, so there is no recovery (finding 3). `lastSyncedAt` does not change. |

**Sources/JotterSync/SyncCoordinator.swift:syncIfStale(maxAge:)**
It writes no stored state. It reads `lastSyncedAt` and then calls `sync()`, which checks `phase` again. See the `sync()` table.

**Sources/JotterSync/SyncCoordinator.swift:pushOutbox(for:epoch:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await retrying("upload")` (187) | `enqueue` replaces an entry of `batch` that has the same `noteID`, and lines 192–193 then remove the newer edit (finding 1). `enqueue` with a new note appends it, which is safe. `signOut` / `switchAccount` reset `outbox` and increase `epoch`, and `ensureCurrent` (190) throws. `status` reads `outbox.count`. | `outbox` in memory and on disk does not change. The server may already have the batch, and sending it again is safe because the upload is idempotent. Recovery: the next `sync()`. |

**Sources/JotterSync/SyncCoordinator.swift:pullChanges(for:epoch:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await retrying("fetchChanges")` (203) | `signOut` sets `cursor` to nil. `switchAccount` does not reset `cursor` (finding 2). `enqueue` writes `outbox`. `status` reads `phase`. | `cursor` and the store do not change. Recovery: the next `sync()`. |
| `try await downloadAttachments(...)` (213) | `signOut` / `switchAccount` increase `epoch`, and `ensureCurrent` (214) throws. `enqueue` writes `outbox`, and `store.apply` keeps the newer local edits. `status` reads `phase`. | `cursor` in memory and on disk is already `page.nextCursor` (208–209), and the page's changes are not applied. No later call recovers them (finding 3). |

**Sources/JotterSync/SyncCoordinator.swift:downloadAttachments(_:for:)**
No stored state. It builds a local dictionary only.

**Sources/JotterSync/SyncCoordinator.swift:uploadAttachment(_:data:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await retrying("reserveUpload")` (257) | `uploadAttachment` for the same id reads `activeUploads` and returns at once. `signOut` / `switchAccount` reset `activeUploads` and increase `epoch`, and `ensureCurrent` (260) throws. `status` reads `activeUploads.count`. | `activeUploads` keeps `attachment.id`, and `uploadingAttachments` stays above zero. Only `signOut` / `switchAccount` recover it (finding 4). |
| `try await retrying("put")` (261) | Same as above. | Same as above. The reserved ticket is also not used. When `markUploaded` (266) throws, the result is the same. |

**Sources/JotterSync/SyncCoordinator.swift:retrying(_:_:)**
No stored state. It is `nonisolated` and reads only `let` properties.
