### Edit during upload is lost from the outbox
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:193`
- **Score:** 10 (Blocking)
- **What:** `pushOutbox` removes sent changes by `noteID` after the `await` on `client.upload`, but `enqueue(_:)` can run during that `await` and put a newer edit into the same slot (`outbox[index] = change`), so the removal also deletes the newer edit that was never sent.
- **Why:** The user's latest edit is never uploaded and is also removed from the saved outbox by `store.saveOutbox(outbox)`, so the edit is lost.
- **Fix:** Remove only the changes that were sent, by matching their change `id`:
```diff
-            let sent = Set(batch.map(\.noteID))
-            outbox.removeAll { sent.contains($0.noteID) }
+            let sent = Set(batch.map(\.id))
+            outbox.removeAll { sent.contains($0.id) }
```

### Cursor is saved before the page is applied
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:208`
- **Score:** 9 (Blocking)
- **What:** `pullChanges` sets `cursor` and calls `store.saveCursor(page.nextCursor)` before `downloadAttachments` (line 213) and `store.apply` (line 216), so a failure between them leaves the cursor past changes that were never applied.
- **Why:** If an attachment download fails (for example, no network, or a non-transient error), the task is cancelled, or `apply` throws, the next sync starts after that page and the local store never gets those remote changes.
- **Fix:** Move `cursor = page.nextCursor` and `try store.saveCursor(page.nextCursor)` after `try store.apply(page.changes, attachmentData: downloaded)`.

### `switchAccount` keeps the old account's cursor
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:121`
- **Score:** 9 (Blocking)
- **What:** `switchAccount(to:)` clears `outbox`, `activeUploads` and `lastSyncedAt` after `store.removeAll()`, but it does not set `cursor = nil`. The new account's first `fetchChanges` therefore sends the old account's `changedAfter` date.
- **Why:** The new account does not download any of its notes that changed before the old account's last sync. Then `saveCursor` saves that wrong position, so the next syncs do not download those notes either.
- **Fix:**
```diff
         account = newAccount
         outbox = []
+        cursor = nil
         activeUploads = []
```

### Failed attachment upload stays in `activeUploads`
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:254`
- **Score:** 8 (Blocking)
- **What:** `uploadAttachment` puts the attachment ID into `activeUploads` and removes it only on success. When `reserveUpload`, `put` or `markUploaded` throws, the ID stays in the set.
- **Why:** Every later call for that attachment returns at once at the `!activeUploads.contains(attachment.id)` guard, with no error. The attachment does not upload again until sign-out or a restart, and `status.uploadingAttachments` stays too high.
- **Fix:** Use a `defer` so the ID is removed on every exit, and only when the account did not change:
```diff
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
