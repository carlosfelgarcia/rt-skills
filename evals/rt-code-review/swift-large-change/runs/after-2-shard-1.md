### Refresh writes a stale copy of the subscription
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:246`
- **Score:** 8 (Blocking)
- **What:** `refresh` reads `subscription` at line 214, before the `fetchFeed` await. After the await, `apply(feed, etag:, to: subscription)` writes that old copy back with `subscriptions[subscription.id] = updated` (line 292), and the code does not read the subscription again.
- **Why:** If `unsubscribe(from:)` completes during the fetch, the refresh adds the subscription and its episodes back and saves them, so the server and the device do not agree. A `setAutoDownload` change made during the fetch is also lost.
- **Fix:** After `try ensureCurrent(gen)`, read the subscription again and pass the current value.
```diff
         try ensureCurrent(gen)
+        guard let current = subscriptions[podcastID] else { return }
 
         switch response {
@@
         case .modified(let feed, let etag):
-            let added = apply(feed, etag: etag, to: subscription)
+            let added = apply(feed, etag: etag, to: current)
```

### A failed position upload stops all later uploads
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:392`
- **Score:** 8 (Blocking)
- **What:** When `retry.run` throws (for example, when the device is offline after all retries), `sendPendingPositions` exits before line 400, so `positionUpload` keeps the failed task.
- **Why:** `schedulePositionUpload` returns early at `guard positionUpload == nil`, so no position is sent again until the next sign-in. `uploadPendingPositions()` only throws the old error again, because it awaits `positionUpload?.value` of the failed task.
- **Fix:** Clear the task on the failure branch while the generation is the same.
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

### A 304 refresh keeps the old failure state
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:308`
- **Score:** 8 (Blocking)
- **What:** `markFresh` sets `lastAttemptAt` and `lastRefreshedAt`, but it does not set `consecutiveFailures` to 0 or `lastError` to nil. `apply` does reset them.
- **Why:** A failed refresh keeps the etag. So when the device comes back online, the next refresh often gets `.notModified`. The row then keeps its error text ("Couldn't update: you're offline."), and `RefreshSchedule` keeps the longer wait, as for a failing feed.
- **Fix:**
```diff
         subscription.lastAttemptAt = date
         subscription.lastRefreshedAt = date
+        subscription.consecutiveFailures = 0
+        subscription.lastError = nil
         subscriptions[podcastID] = subscription
```

### A paused download is lost when resume comes first
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:244`
- **Score:** 8 (Blocking)
- **What:** `requeueIfPaused` reads `isPaused` when the cancelled task ends, not when `pauseDownloads()` cancelled it. If `resumeDownloads()` runs before the cancellation ends, `isPaused` is false, so the code releases the reservation and drops the item.
- **Why:** The user taps pause and then resume, and the download that was running disappears with no failure shown. Also, `cancelDownload` on a running item before an earlier pause ends puts the item back in the queue.
- **Fix:** Make the decision at cancel time. In `pauseDownloads()`, put each active item back in the queue at once and clear `active`, so the token check in `requeueIfPaused` fails for the old tasks.
```diff
         isPaused = true
-        for entry in active.values {
+        for entry in active.values.sorted(by: { $0.item.queuedAt > $1.item.queuedAt }) {
             entry.task.cancel()
+            queue.pushFront(entry.item)
         }
+        active = [:]
```

### Two downloads of one episode remove extra played files
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:28`
- **Score:** 8 (Blocking)
- **What:** `download` checks `isIdle` at line 25, then suspends in `makeRoom`. A second `download` of the same episode (a double tap, or a tap during `downloadAll` from an auto-download refresh) gets the space that the first call freed, and queues the episode.
- **Why:** The first call then continues its `while bytes > availableBytes` loop against the second call's reservation. It removes more played downloads, then returns at line 29 with nothing queued. Played files are deleted for no reason.
- **Fix:** Before `makeRoom`, mark the episode as preparing (for example, a `preparing: Set<Episode.ID>` that `isIdle` reads), and remove the mark with `defer`.

### finish records the download before the file is moved in
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:205`
- **Score:** 7 (Should-fix)
- **What:** `finish` sets `downloads[episodeID]` and `usedBytes` before `await files.moveIn`. When `moveIn` throws, the catch branch sets only `failures[episodeID]` and leaves the record in place.
- **Why:** The episode shows `.downloaded`, because `downloadState` checks `downloads` before `failures`. `localFile(for:)` returns a URL with no file behind it, the failure is not counted in the status, and the next `persist()` saves the record. Nothing recovers it. During the suspension, `localFile` also returns a URL for a file that is not there yet.
- **Fix:** Call `files.moveIn` first. Write `downloads`, `usedBytes`, `resumeData` and `failures` only after it succeeds. On failure, call `files.discard(file.location)`, set the failure, then call `pumpQueue()` and `publish()`.

### Rejected resume data is used again on each retry
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:227`
- **Score:** 7 (Should-fix)
- **What:** `fail` writes `resumeData` only for `.interrupted(data?)`, and it never removes the data when the error is `DownloadError.resumeRejected`.
- **Why:** `start` sends the same rejected data again (line 165), so each retry fails with `.fileChanged` until the app relaunches. Podcast files often change on the server because of dynamic ad insertion.
- **Fix:**
```diff
-        if case DownloadError.interrupted(let data?) = error {
-            resumeData[episodeID] = data
-        }
+        switch error {
+        case DownloadError.interrupted(let data?): resumeData[episodeID] = data
+        case DownloadError.resumeRejected: resumeData[episodeID] = nil
+        default: break
+        }
```

### cancelDownload doc says resume data is kept
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:40`
- **Score:** 4 (Should-fix)
- **What:** The doc says "A running transfer keeps its resume data". But `runDownload` sends `CancellationError` to `requeueIfPaused`, which saves no resume data, and `URLSessionEpisodeDownloader` changes `.cancelled` to `CancellationError` with no data.
- **Why:** Callers expect a cancelled or paused download to continue where it stopped, but it starts again from zero.
- **Fix:** Change the doc to say a cancelled transfer starts again from the beginning, or keep the resume data on cancellation.

## Await tables

**Sources/EarshotKit/Library/LibraryController.swift:signOut**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.removeAll()` (124) | `signIn` can restore a new account. `publish()` at 125 then sends the new account's status, which is correct. Other entry points see `account == nil` or empty state. | No throw. The state is already reset at 117. A file that cannot be removed is only logged in `DownloadFiles`, and nothing recovers it. The `store.removeAll` failure at 120 is only logged. |

**Sources/EarshotKit/Library/LibraryController.swift:subscribe(to:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { fetchFeed }` (140) | `subscribe` of the same feed: both continue, and line 151 stops the second one. `signOut`: `ensureCurrent` at 149 catches it. | Throws before any write. No state changes. |
| `retry.run { addSubscription }` (146) | Same as above. | Throws before any write. If the call succeeds and then `ensureCurrent` throws, the server has the subscription and the device does not. Nothing recovers this (rare). |

**Sources/EarshotKit/Library/LibraryController.swift:unsubscribe(from:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { removeSubscription }` (173) | `refresh` of the same podcast writes its stale copy back (finding at line 246). `download` of its episodes queues items, and the loop at 180 removes them. | Throws before any write. No state changes. |
| `files.remove(removedFiles)` (197) | All state is written and saved at 195–196. A cancelled active task goes to `requeueIfPaused`. | No throw. A file that is not removed is only logged. |

**Sources/EarshotKit/Library/LibraryController.swift:refresh(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { fetchFeed }` (229) | `unsubscribe` and `setAutoDownload` change `subscriptions[podcastID]`, and `apply` overwrites it with the stale copy (finding). `refresh` of the same podcast returns at 217. `signOut` is caught at 233 and 239. | The catch branch writes the failure with `recordRefreshFailure` and saves it. The `defer` removes `refreshing`. |
| `downloadAll(added)` (249) | `refreshing` still holds the ID, and `subscriptionSummaries` shows the podcast as refreshing. `download` re-checks each episode. | Per-item errors go into `failures`. The feed state is already saved at 247. |

**Sources/EarshotKit/Library/LibraryController.swift:refreshAll(includingNotDue:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `group.next()` and child `refresh` calls (265–273) | All entry points. Each child `refresh` checks its own state. | `try?` drops errors. `refresh` records them on the subscription. |

**Sources/EarshotKit/Library/LibraryController.swift:markPlayed(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `removeDownload(episodeID)` (348) | The position is already recorded and saved at 346. | No throw. |

**Sources/EarshotKit/Library/LibraryController.swift:uploadPendingPositions()**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `positionUpload?.value` (360) | `record` adds pending positions. `schedulePositionUpload` does nothing while the task is set. | It throws the task's error, and `positionUpload` stays set to the failed task, with no recovery (finding at line 392). |

**Sources/EarshotKit/Library/LibraryController.swift:sendPendingPositions(after:generation:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `Task.sleep(for:)` (384) | `record` adds positions, and the batch at 386 includes them. `signOut` cancels the task. | Cancellation from sign-out: `resetState` clears `positionUpload`. |
| `retry.run { uploadPositions }` (392) | `record` changes `pendingPositions`, and line 397 compares values before it removes them, which is correct. `schedulePositionUpload` does nothing. | On throw, `positionUpload` is never set to nil, so no upload runs again in this session (finding). |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:download(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `makeRoom(for:)` (28) | `download` of the same episode sees it as idle, and the first call removes more files (finding). `unsubscribe` is caught by the re-check at 29. | `storageFull` is thrown after any evictions, and those are saved. Nothing is reserved. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:removeDownload(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.remove` (59) | The state is written and saved at 55–57. | No throw. A file that is not removed is only logged. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:downloadAll(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `download(id)` (114) | All entry points. `download` re-checks the episode and whether it is idle. | Each error goes into `failures[id]`. A retry from the UI recovers it. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:makeRoom(for:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.remove(victims…)` (141) | `download` calls read the new `availableBytes` and can reserve that space first. The loop checks again. | A later loop pass can throw after files were removed. Those removals are saved, and that is acceptable. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:runDownload(_:token:request:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `downloader.download` (174) | `pauseDownloads` followed by `resumeDownloads` changes `isPaused` before `requeueIfPaused` reads it (finding at line 244). `cancelDownload`, `unsubscribe` and `signOut` are handled by the token check. | `fail` keeps the rejected resume data (finding at line 227). Cancellation goes to `requeueIfPaused`. |
| `finish(...)` (175) | See `finish`. | See `finish`. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:finish(_:token:file:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.discard` (186, 194) | The state is already settled. | No throw. |
| `files.moveIn` (213) | `localFile(for:)`, `downloadState` and `downloadOverview` read the record of a file that is not there yet. | On throw, `downloads[episodeID]` and `usedBytes` stay set with no file, and the failure is hidden behind `.downloaded`. Nothing recovers it (finding at line 205). |
