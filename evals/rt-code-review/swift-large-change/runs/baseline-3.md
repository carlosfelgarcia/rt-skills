### Refresh writes back a stale subscription copy
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:246`
- **Score:** 8 (Blocking)
- **What:** `refresh(_:)` reads `subscription` at line 214, before the `await` on `client.fetchFeed`. After the `await` it gives that old copy to `apply`, and `apply` writes it back with `subscriptions[subscription.id] = updated` (line 292). Nothing checks again that the subscription still exists.
- **Why:** This is actor reentrancy. If `unsubscribe(from:)` completes during the fetch, the refresh adds back the subscription and its episodes, and the server no longer follows that podcast. If `setAutoDownload(_:for:)` runs during the fetch, the old `autoDownload` value comes back, and line 248 can then queue downloads that the user just turned off.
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
- **What:** `sendPendingPositions` sets `positionUpload = nil` only when it succeeds (lines 388 and 400). When `retry.run { client.uploadPositions }` throws, for example when the device is offline, `positionUpload` keeps the failed task.
- **Why:** `schedulePositionUpload` has the guard `positionUpload == nil` (line 375), so no upload starts again for the rest of the session. `uploadPendingPositions()` (line 360) only throws the old error again. Positions stay pending, and the next `signOut()` deletes them.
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

### A 304 refresh does not clear the failure state
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:305`
- **Score:** 8 (Blocking)
- **What:** `markFresh` sets `lastAttemptAt` and `lastRefreshedAt` but does not reset `consecutiveFailures` or `lastError`. `apply` resets both (lines 290–291).
- **Why:** A feed that failed (for example offline) and then recovers usually gets `.notModified`, because it has an etag. After that, `RefreshSchedule.wait(afterFailures:)` continues to back off, and `LibraryViewModel.subtitle(for:)` continues to show "Couldn't update…" although the refresh succeeded.
- **Fix:**
```diff
         subscription.lastAttemptAt = date
         subscription.lastRefreshedAt = date
+        subscription.consecutiveFailures = 0
+        subscription.lastError = nil
         subscriptions[podcastID] = subscription
```

### Download record is saved before its file is moved in
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:205`
- **Score:** 7 (Should-fix)
- **What:** `finish` adds the record to `downloads` and adds its size to `usedBytes` before `await files.moveIn` (line 213). When `moveIn` throws, the `catch` sets a failure but keeps the record.
- **Why:**
  - `downloadState` returns `.downloaded`, because the `downloads` check comes first. `localFile(for:)` returns a URL with no file, and the bytes count against the storage limit.
  - `isIdle` is false, so the user cannot download the episode again. The next `persist()` saves the bad record.
  - During the `await`, `removeDownload` or eviction can also remove the record before the file arrives. The file then stays in the folder and is never counted.
- **Fix:** Call `try await files.moveIn` first. Add the record and `usedBytes` only after it succeeds, and do the check on `active`/`token` before the move. On failure, set only `failures[episodeID]`.

### Cancel outcome depends on the current isPaused, not the cause
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:244`
- **Score:** 7 (Should-fix)
- **What:** `requeueIfPaused` reads `isPaused` when the cancelled task settles, not the value when `pauseDownloads()` cancelled it. `pauseDownloads()` keeps the cancelled entries in `active`.
- **Why:** This gives a silent wrong result in two cases:
  - If `resumeDownloads()` runs before the cancelled tasks settle, which a quick pause/resume tap causes, each paused download is dropped and its reservation is released. No failure is recorded.
  - If `cancelDownload(_:)` cancels a running download while downloads are paused, the download goes back into the queue.
- **Fix:** Add a `requeueOnCancel` flag to `ActiveDownload`. Set it in `pauseDownloads()`, and make `requeueIfPaused` read `entry.requeueOnCancel` instead of `isPaused`.

### Rejected resume data is sent again on every retry
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:227`
- **Score:** 7 (Should-fix)
- **What:** `fail` changes `resumeData[episodeID]` only for `DownloadError.interrupted(let data?)`. When the error is `DownloadError.resumeRejected`, the old resume data stays, and `start` (line 165) sends it again.
- **Why:** After the server file changes, each retry gets 412/416 again, so the episode cannot download until the app restarts.
- **Fix:**
```diff
         if case DownloadError.interrupted(let data?) = error {
             resumeData[episodeID] = data
+        } else if case DownloadError.resumeRejected = error {
+            resumeData[episodeID] = nil
         }
```

### A cancelled refresh is recorded as a feed failure
- **Where:** `Sources/EarshotKit/Networking/HTTPClient.swift:20`
- **Score:** 7 (Should-fix)
- **What:** `URLSessionHTTPClient.send` translates only the offline codes. A cancelled task gets `URLError(.cancelled)` from `session.data(for:)`, and this error passes through unchanged. The check `error is CancellationError` in `refresh` (`LibraryController.swift:234`) does not match it. `URLSessionEpisodeDownloader.translate` handles this case (line 101), but `send` does not.
- **Why:** When the caller cancels a refresh (for example, the screen of `refreshAll` goes away), the feed gets a failure with reason `.other`, `consecutiveFailures` increases, and the back-off starts.
- **Fix:** In `send`, catch `URLError` with code `.cancelled` and throw `CancellationError()`, as `URLSessionEpisodeDownloader.translate` does.

### Cancel and pause do not keep resume data
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:39`
- **Score:** 5 (Should-fix)
- **What:** The doc of `cancelDownload(_:)` says "A running transfer keeps its resume data, so a later download continues where it stopped." But task cancellation makes `URLSessionEpisodeDownloader.translate` return `CancellationError()` before it reads `downloadTaskResumeData` (`EpisodeDownloader.swift:101`). Also, `requeueIfPaused` stores no resume data.
- **Why:** A cancelled or paused episode downloads again from byte 0, and callers that trust the doc do not expect this.
- **Fix:** Use `cancel(byProducingResumeData:)` and store the data in `requeueIfPaused`, or correct the doc of `cancelDownload(_:)` and `pauseDownloads()`.
