### Upload drops a newer edit to the same note
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:193`
- **Score:** 10 (Blocking)
- **What:** `pushOutbox` removes outbox entries by `noteID` after `await client.upload(batch, ...)`. While that upload is in progress, `enqueue(_:)` can replace the batch's change for the same note with a newer edit (`outbox[index] = change`), and `outbox.removeAll { sent.contains($0.noteID) }` then removes the newer edit too.
- **Why:** The latest edit is never uploaded and is removed from the saved outbox (`store.saveOutbox(outbox)`), so the server and other devices never get it. A later `signOut` or `switchAccount` (`store.removeAll()`) then deletes the only copy.
- **Fix:** Remove only the changes that were sent, matching them by change `id`:
```diff
-            let sent = Set(batch.map(\.noteID))
-            outbox.removeAll { sent.contains($0.noteID) }
+            let sent = Set(batch.map(\.id))
+            outbox.removeAll { sent.contains($0.id) }
```

### Cursor saved before the page is applied
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:208`
- **Score:** 9 (Blocking)
- **What:** `pullChanges` sets `cursor = page.nextCursor` and calls `store.saveCursor(page.nextCursor)` before `downloadAttachments` and `store.apply(page.changes, ...)`. When an attachment download fails (no network, or a 404 after retries) or `apply` throws, the saved cursor has already moved past that page.
- **Why:** The next sync fetches changes after the new cursor, so that page's remote changes are never applied locally. A common network failure in the middle of a sync loses notes on this device for good.
- **Fix:** Move `cursor = page.nextCursor` and `try store.saveCursor(page.nextCursor)` to after `try store.apply(page.changes, attachmentData: downloaded)`.

### switchAccount keeps the old account's cursor
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:121`
- **Score:** 9 (Blocking)
- **What:** `switchAccount(to:)` calls `store.removeAll()` and resets `outbox`, `activeUploads` and `lastSyncedAt`, but it does not reset `cursor`. The in-memory `cursor` of the old account stays in place.
- **Why:** The first `sync()` for the new account calls `client.fetchChanges(for: newAccount.id, since: oldCursor)`, so the new account's notes from before that time are never downloaded. The next `saveCursor` then saves that wrong cursor.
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
- **What:** `uploadAttachment` inserts the ID into `activeUploads` and removes it only on success. A throw from `reserveUpload`, from `put` or from `markUploaded` leaves the ID in the set.
- **Why:** Every later `uploadAttachment` call for that attachment hits `!activeUploads.contains(attachment.id)` and returns at once with no error. The file never uploads until sign-out, and `status.uploadingAttachments` stays too high.
- **Fix:** Add a `defer` right after the insert. Check the epoch so it does not change a new account's state:
```diff
         activeUploads.insert(attachment.id)
         publish()
+        defer {
+            if epoch == startEpoch {
+                activeUploads.remove(attachment.id)
+                publish()
+            }
+        }
```
Then remove the two lines after `markUploaded` that do this work now.
