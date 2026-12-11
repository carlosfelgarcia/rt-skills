### Failed position upload blocks all later uploads
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:392`
- **Score:** 8 (Blocking)
- **What:** When `retry.run` or `ensureCurrent` throws in `sendPendingPositions`, the function exits before it sets `positionUpload = nil`. Only lines 388, 400 and 547 (`resetState`) clear `positionUpload`.
- **Why:** After one failed upload, for example when the device is offline for longer than the 3 retry attempts, `schedulePositionUpload` exits at `guard positionUpload == nil` on every call. `uploadPendingPositions()` then only throws the old error again from `positionUpload?.value`. Position sync stays stopped until the user signs out or the app restarts.
- **Fix:**
```diff
     private func sendPendingPositions(after delay: Duration, generation gen: Int) async throws {
         try await Task.sleep(for: delay)
         try ensureCurrent(gen)
+        defer { if gen == generation { positionUpload = nil } }
         let batch = pendingPositions
         guard !batch.isEmpty else {
-            positionUpload = nil
             return
         }
         try await retry.run { [client] in
             try await client.uploadPositions(Array(batch.values))
         }
         try ensureCurrent(gen)
         for (episodeID, position) in batch where pendingPositions[episodeID] == position {
             pendingPositions[episodeID] = nil
         }
-        positionUpload = nil
         persist()
-        schedulePositionUpload()
+        Task { self.schedulePositionUpload() } // or reschedule after the defer has run
         publish()
     }
```
Another fix is to catch the error, set `positionUpload = nil`, and schedule a retry with backoff.

### Refresh writes a stale subscription back after its await
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:246`
- **Score:** 8 (Blocking)
- **What:** `refresh` reads `subscription` at line 214, before the `fetchFeed` await. After the await, it gives that old copy to `apply`, and line 292 writes it back with `subscriptions[subscription.id] = updated`. There is no new check that the subscription still exists or has not changed.
- **Why:** If `unsubscribe(from:)` finishes while the fetch runs, the refresh adds back the podcast and its episodes on this device after the server has removed them. If `setAutoDownload` runs during the fetch, the refresh changes `autoDownload` back to its old value. In both cases line 248 can then auto-download episodes that the user does not want.
- **Fix:**
```diff
         case .modified(let feed, let etag):
-            let added = apply(feed, etag: etag, to: subscription)
+            guard let current = subscriptions[podcastID] else { return }
+            let added = apply(feed, etag: etag, to: current)
```

### Failed move keeps a download record with no file
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:215`
- **Score:** 7 (Should-fix)
- **What:** `finish` adds the `DownloadRecord` to `downloads` and adds its bytes to `usedBytes` before `files.moveIn`. When `moveIn` throws, the catch block only sets `failures[episodeID]`. The record and the byte count stay.
- **Why:** `downloadState(of:)` checks `downloads` first, so the episode shows as `.downloaded`, and the failure is not counted in `failedDownloadCount`. `localFile(for:)` returns a URL to a file that does not exist. The next `persist()` saves the bad record to disk.
- **Fix:**
```diff
         } catch {
             logger.error("Could not keep a download: \(String(describing: error))")
+            if downloads[episodeID] == record {
+                downloads[episodeID] = nil
+                usedBytes -= record.byteCount
+            }
+            await files.discard(file.location)
             failures[episodeID] = DownloadFailure(error, at: now())
+            persist()
             publish()
         }
```

### Rejected resume data is sent again on every retry
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:227`
- **Score:** 7 (Should-fix)
- **What:** `fail` changes `resumeData[episodeID]` only for `DownloadError.interrupted(data?)`. When the error is `DownloadError.resumeRejected`, the resume data that the server rejected stays, and `start` at line 165 sends it again.
- **Why:** After a 412 or 416, each retry of that episode fails again with `resumeRejected`. The episode cannot download until the next launch.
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

### A fast pause and resume drops the running downloads
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:244`
- **Score:** 7 (Should-fix)
- **What:** `requeueIfPaused` reads `isPaused` when the cancelled task ends, not when `pauseDownloads()` cancelled it.
- **Why:** If `resumeDownloads()` runs before the cancelled tasks end, `isPaused` is false when they end. The downloads are then removed from `active` without being queued again and without a failure. They disappear from the downloads screen with no message.
- **Fix:** When `pauseDownloads()` cancels a task, record that the pause stopped it (for example in a `Set<UUID>` of paused tokens). In `requeueIfPaused`, check that set instead of `isPaused`.

### Very large feed durations crash the duration text
- **Where:** `Sources/EarshotKit/Utilities/DurationText.swift:11`
- **Score:** 7 (Should-fix)
- **What:** `Int((seconds / 60).rounded())` (line 11) and `Int(seconds)` (line 40) stop the app when the value is larger than `Int.max`. `EpisodeDTO.episode(podcastID:)` accepts any finite positive `durationSeconds` from the server, with no upper limit.
- **Why:** One feed with a very large duration value (more than about 5.5e20 seconds) crashes the app each time `PodcastDetailViewModel.detail(for:)` shows that episode. The episode is saved, so the crash happens again after each launch.
- **Fix:** Put an upper limit on the value before the conversion, for example `let safe = min(seconds, 1_000_000 * 3600)`. You can also refuse such values in `EpisodeDTO`.

### cancelDownload doc promises resume data that is never kept
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:40`
- **Score:** 4 (Should-fix)
- **What:** The doc comment says "A running transfer keeps its resume data". But `URLSessionEpisodeDownloader.translate` changes `.cancelled` into `CancellationError()`, which drops `downloadTaskResumeData`, and `requeueIfPaused` stores no resume data.
- **Why:** After a cancel or a pause, the download starts again from byte 0, which is not what the doc says callers will get.
- **Fix:** Change the doc comment so it says that the download starts again from the beginning. Or, if resume is needed, cancel the transfer with `cancel(byProducingResumeData:)` and keep the data.

### A typed address with a port and no scheme is refused
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:59`
- **Score:** 4 (Should-fix)
- **What:** `trimmed.contains(":")` treats text such as `example.com:8080/feed` as text that already has a scheme. `URL(string:)` then reads `example.com` as the scheme, and `normalize` throws `invalidFeedURL`.
- **Why:** The user sees "is not a feed address" for a valid feed address.
- **Fix:** Add `https://` unless the text matches a scheme followed by `//`, or unless its scheme is one of `podcastSchemes`. For example, use `trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:(//)?", options: .regularExpression)` together with a check for a known scheme.
