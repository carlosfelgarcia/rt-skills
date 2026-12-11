### Edit made during upload is dropped from the outbox
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:192`
- **Score:** 10 (Blocking)
- **What:** `pushOutbox` takes a copy of the batch and then waits on `client.upload`. After the wait, it removes outbox entries by `noteID`. But `enqueue(_:)` can run during that wait and replace the entry for the same note with a newer edit (`outbox[index] = change`). The removal then deletes that newer edit, which was never uploaded.
- **Why:** A user who edits a note while a sync runs loses that edit. The server has only the older version, and the outbox saved by `store.saveOutbox(outbox)` no longer holds the new edit.
- **Fix:** Remove by the change's own `id`, so an entry that replaced a sent one stays in the outbox.
```diff
-            let sent = Set(batch.map(\.noteID))
-            outbox.removeAll { sent.contains($0.noteID) }
+            let sent = Set(batch.map(\.id))
+            outbox.removeAll { sent.contains($0.id) }
```

### Cursor is saved before the page is applied
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:208`
- **Score:** 9 (Blocking)
- **What:** `pullChanges` sets `cursor = page.nextCursor` and calls `store.saveCursor(page.nextCursor)` first. Only after that does it run `downloadAttachments`, `ensureCurrent` and `store.apply(page.changes, ...)`, and each of those can throw.
- **Why:** If an attachment download fails (for example, no network), the task is cancelled, or `apply` throws, the saved cursor is already past this page. The next sync starts after it, so the page's remote changes never reach the local store.
- **Fix:** Move `cursor = page.nextCursor` and `try store.saveCursor(page.nextCursor)` below `try store.apply(page.changes, attachmentData: downloaded)`.

### switchAccount keeps the old account's cursor
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:114`
- **Score:** 8 (Blocking)
- **What:** `switchAccount(to:)` deletes the store and resets `outbox`, `activeUploads` and `lastSyncedAt`. It does not reset `cursor`, while `signOut()` does set `cursor = nil`.
- **Why:** The first sync for the new account calls `fetchChanges(for: newAccount.id, since: cursor)` with the old account's position. Every note the new account changed before that date is never downloaded, and the advanced cursor is then saved for the new account.
- **Fix:**
```diff
         account = newAccount
         outbox = []
+        cursor = nil
         activeUploads = []
```

### Failed attachment upload stays in activeUploads
- **Where:** `Sources/JotterSync/SyncCoordinator.swift:267`
- **Score:** 8 (Blocking)
- **What:** In `uploadAttachment`, `activeUploads.remove(attachment.id)` runs only on success. If `reserveUpload`, `put` or `markUploaded` throws (for example, offline after the retries), the id stays in `activeUploads`.
- **Why:** Each later `uploadAttachment` call for that attachment hits `!activeUploads.contains(attachment.id)` and returns at once with no error. The file never uploads until sign-out, and `status.uploadingAttachments` stays too high.
- **Fix:** Release the id on every exit from the current epoch, right after `activeUploads.insert(attachment.id)`:
```diff
         activeUploads.insert(attachment.id)
+        defer {
+            if startEpoch == epoch {
+                activeUploads.remove(attachment.id)
+                publish()
+            }
+        }
```
and delete the `activeUploads.remove` and `publish()` lines at the end.
