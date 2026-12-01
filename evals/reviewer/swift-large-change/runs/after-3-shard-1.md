### Refresh writes a stale subscription back after its fetch
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:246`
- **Score:** 8 (Blocking)
- **What:** `refresh(_:)` reads `subscription` before the `await` on `fetchFeed` at line 229. After the `await`, it gives that old copy to `apply(_:etag:to:)`, which writes `subscriptions[subscription.id] = updated` and adds the feed's episodes again. Nothing checks that the subscription still exists or is unchanged.
- **Why:** If `unsubscribe(from:)` completes during the fetch, the refresh adds the podcast and its episodes back on the device, but the server no longer has the subscription. With `autoDownload` on, it also queues downloads for the podcast. If `setAutoDownload(_:for:)` runs during the fetch, the refresh puts back the old `autoDownload` value.
- **Fix:**
```diff
         try ensureCurrent(gen)
+        guard let current = subscriptions[podcastID] else { return }
 
         switch response {
 ...
         case .modified(let feed, let etag):
-            let added = apply(feed, etag: etag, to: subscription)
+            let added = apply(feed, etag: etag, to: current)
```

### A failed position upload stops all later uploads
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:392`
- **Score:** 8 (Blocking)
- **What:** When `retry.run` throws in `sendPendingPositions`, for example when the device is offline, `positionUpload` keeps the finished, failed task. Only the success paths at lines 388 and 400 set it to nil.
- **Why:** `schedulePositionUpload` returns early on `guard positionUpload == nil`, so no later `savePosition` or `markPlayed` starts an upload. `uploadPendingPositions()` gets the old error again at once and never tries again. Positions stop syncing until the next sign-in.
- **Fix:**
```diff
-        try await retry.run { [client] in
-            try await client.uploadPositions(Array(batch.values))
-        }
+        do {
+            try await retry.run { [client] in
+                try await client.uploadPositions(Array(batch.values))
+            }
+        } catch {
+            if gen == generation { positionUpload = nil }
+            throw error
+        }
```

### A failed file move leaves a download record with no file
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:215`
- **Score:** 7 (Should-fix)
- **What:** `finish` writes `downloads[episodeID]` and adds to `usedBytes` (lines 205–206) before `await files.moveIn`. When `moveIn` throws, the catch only sets `failures[episodeID]`. The record and the bytes stay, and the staged file at `file.location` is not discarded.
- **Why:** `downloadState(of:)` checks `downloads` first and returns `.downloaded`, so the user does not see the failure. `localFile(for:)` returns a URL with no file, and the next `persist()` saves the record. The staged audio file also stays on disk.
- **Fix:**
```diff
         } catch {
             logger.error("Could not keep a download: \(String(describing: error))")
+            if downloads[episodeID] == record {
+                downloads[episodeID] = nil
+                usedBytes -= record.byteCount
+                persist()
+            }
+            await files.discard(file.location)
             failures[episodeID] = DownloadFailure(error, at: now())
             publish()
         }
```

### Pause and then resume drops the running downloads
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:244`
- **Score:** 7 (Should-fix)
- **What:** `requeueIfPaused` finds why a task was cancelled by reading `isPaused` when the task ends, not when it was cancelled.
- **Why:** If `resumeDownloads()` runs before the cancelled transfers end, `isPaused` is false. The running downloads then lose their space and are dropped with no failure, so they show as not downloaded. The opposite order also fails: `cancelDownload` and then `pauseDownloads` puts a download the user cancelled back in the queue.
- **Fix:** Store the reason on the entry when the task is cancelled: add `var requeueOnCancel = false` to `ActiveDownload`. Set it to true in `pauseDownloads()` before `task.cancel()`. Check `entry.requeueOnCancel` in place of `isPaused` at line 244.

### Rejected resume data is used again on every retry
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:227`
- **Score:** 7 (Should-fix)
- **What:** `fail` sets `resumeData[episodeID]` only for `DownloadError.interrupted` with data. It never clears it for `DownloadError.resumeRejected` or any other error.
- **Why:** After the server rejects the resume data, every later `download(_:)` calls `start`, which sends the same rejected data in `DownloadRequest`. The download fails with `.fileChanged` each time until sign-out.
- **Fix:**
```diff
         if case DownloadError.interrupted(let data?) = error {
             resumeData[episodeID] = data
+        } else {
+            resumeData[episodeID] = nil
         }
```

### Sign-out ignores a failure to remove the library file
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:122`
- **Score:** 7 (Should-fix)
- **What:** When `store.removeAll(for:)` throws, `signOut()` only logs the error. It then calls `files.removeAll()`, which removes every downloaded file.
- **Why:** At the next sign-in, `store.load` gives back the old library. Its `DownloadRecord`s point to files that no longer exist, so episodes show as `.downloaded`, `localFile(for:)` returns missing files, and `usedBytes` counts bytes that are not on disk. The caller and the user never see the error.
- **Fix:** In the catch, save `LibrarySnapshot.empty` for `current.id` as a fallback, or make `signOut()` throw the error after the state is reset, so a sign-in cannot restore records whose files are deleted.

### Auto-download records failures for episodes that are gone
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:116`
- **Score:** 5 (Should-fix)
- **What:** `refresh` calls `await downloadAll(added)`. If `unsubscribe(from:)` or `signOut()` runs during this call, `download(id)` throws `unknownEpisode`, and `downloadAll` writes `failures[id]` for an episode that no longer exists.
- **Why:** `makeStatus` counts every key in `failures` whose state is not `.downloaded`. `failedDownloadCount` then includes episodes that `downloadOverview()` does not list, and nothing removes them until sign-out.
- **Fix:** In the `catch`, skip ids where `episodes[id] == nil`, or skip `LibraryError.unknownEpisode`, before writing `failures[id]`.

### Cancel and pause do not keep the resume data
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:176`
- **Score:** 4 (Should-fix)
- **What:** The doc comment of `cancelDownload(_:)` says "A running transfer keeps its resume data", and `pauseDownloads()` relies on that. But the `catch is CancellationError` branch saves no resume data, because `URLSessionEpisodeDownloader.translate` turns `.cancelled` into a `CancellationError` with no data.
- **Why:** After a pause and a resume, or a cancel and a new download, a large episode downloads again from the start, and the doc is false.
- **Fix:** Make the downloader return the resume data of a cancelled transfer, for example as `DownloadError.interrupted`, and store it in `requeueIfPaused`. If that is not done, change the doc comment so it does not promise resume.

## Await tables

**Sources/EarshotKit/Library/LibraryController.swift:signOut()**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.removeAll()` L124 | `signIn` (sees `account == nil`, restores and starts work under a new `generation`); other calls see the reset state | `removeAll` does not throw. The earlier `store.removeAll` failure is logged and has no recovery (finding above) |

**Sources/EarshotKit/Library/LibraryController.swift:subscribe(to:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { fetchFeed }` L140 | `subscribe` with the same feed (passes the L135 check; the L151 check stops a second write); `signOut` (L149 `ensureCurrent`) | Throws before any write. No state changes |
| `retry.run { addSubscription }` L146 | Same as above | Throws. The server can have the subscription, with no local change. The user calls it again (`addSubscription` is idempotent) |

**Sources/EarshotKit/Library/LibraryController.swift:unsubscribe(from:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { removeSubscription }` L173 | `refresh(P)` reads `subscriptions[P]` before the fetch and writes it back after (finding 1); a second `unsubscribe` (L177 check) | Throws. No local change |
| `files.remove` L197 | All entry points read state that is already final and saved | No throw |

**Sources/EarshotKit/Library/LibraryController.swift:refresh(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { fetchFeed }` L229 | `unsubscribe` and `setAutoDownload` change `subscriptions[P]`, and L246 overwrites them with the stale copy (finding 1); `signOut` (L233/L239 `ensureCurrent`); `refresh(P)` returns because of `refreshing` | `recordRefreshFailure` saves the failure. The `defer` removes P from `refreshing`. The next `refreshAll` tries again |
| `downloadAll(added)` L249 | `unsubscribe` and `signOut` remove episodes, so `failures` gets orphan entries (finding 7) | The feed is already saved at L247. Failures go to `failures` |

**Sources/EarshotKit/Library/LibraryController.swift:refreshAll(includingNotDue:)**

No stored state. Each child `refresh` has its own table.

**Sources/EarshotKit/Library/LibraryController.swift:markPlayed(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `removeDownload` L348 | All entry points read the position that `record` already saved | No throw |

**Sources/EarshotKit/Library/LibraryController.swift:uploadPendingPositions()**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `positionUpload?.value` L360 | `record` (its schedule call does nothing while a task is set) | Throws the stored error. The failed task stays in `positionUpload`, with no recovery until sign-in (finding 2) |

**Sources/EarshotKit/Library/LibraryController.swift:sendPendingPositions(after:generation:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `Task.sleep` L384 | `record` adds to `pendingPositions`, and the batch includes it; `signOut` cancels the task | Cancellation comes only from `signOut`, and `resetState` sets `positionUpload` to nil |
| `retry.run { uploadPositions }` L392 | `record` changes `pendingPositions` (the L397 compare is correct); `uploadPendingPositions` waits on the task | `positionUpload` stays set to the failed task, and `pendingPositions` stays. No recovery until sign-in (finding 2) |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:download(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `makeRoom(for:)` L28 | `download` of the same episode (L29 check); another `makeRoom` (the L128 loop checks again); `unsubscribe` (L29 check); `signOut` (returns with no error) | `storageFull` is thrown. Downloads removed in an earlier loop pass stay removed and saved. Nothing is reserved |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:removeDownload(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.remove` L59 | `download` can queue the episode again. The remove is queued on `DownloadFiles` before any later `moveIn` | No throw |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:downloadAll(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `download(id)` L114 | `unsubscribe` and `signOut` remove later ids | `failures[id]` is set, also for episodes that are gone (finding 7) |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:makeRoom(for:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.remove` L141 | Other `download` calls reserve the freed bytes, and the `while` checks `availableBytes` again | No throw. The records are removed and saved before the `await` |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:runDownload(_:token:request:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `downloader.download` L174 | `pauseDownloads`, `resumeDownloads`, `cancelDownload`, `unsubscribe` and `signOut` cancel the task or change `isPaused`. `requeueIfPaused` reads `isPaused` when the task ends (finding 4) | `fail` frees the slot and the space, and keeps stale resume data (finding 5). A cancel drops the resume data (finding 8) |
| `finish` L175 | See `finish` | See `finish` |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:finish(_:token:file:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.discard` L186 / L194 | State is final before the `await` | No throw |
| `files.moveIn` L213 | `localFile(for:)` returns the URL before the file is there; any `persist()` saves the record; `removeDownload` and `unsubscribe` remove the record (their remove runs after the move) | `downloads[episodeID]` and `usedBytes` stay, and the staged file stays. No recovery (finding 3) |
