### Position sync stops after one failed upload
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:392`
- **Score:** 8 (Blocking)
- **What:** When `retry.run` throws in `sendPendingPositions`, the function exits before it sets `positionUpload = nil` (lines 388 and 400 are the only resets). The failed task stays in `positionUpload` for the rest of the session.
- **Why:** After one offline upload, `schedulePositionUpload()` returns early at line 375 (`guard positionUpload == nil`), so the app sends no more positions. `uploadPendingPositions()` (line 360) also throws the old error again and does not retry.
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

### Refresh writes a stale subscription after its await
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:246`
- **Score:** 8 (Blocking)
- **What:** `refresh` reads `subscription` at line 214, before the fetch `await`. After the await it calls `apply(feed, etag: etag, to: subscription)` with that old copy, and `apply` writes `subscriptions[subscription.id] = updated` with no new check.
- **Why:** Two cases go wrong. If `unsubscribe` runs during the fetch, the refresh adds the podcast and its episodes back locally, while the server says the account does not follow it. A `setAutoDownload` change made during the fetch is also reverted.
- **Fix:**
```diff
         try ensureCurrent(gen)
+        guard let current = subscriptions[podcastID] else { return }
 ...
-            let added = apply(feed, etag: etag, to: subscription)
+            let added = apply(feed, etag: etag, to: current)
```

### Pause then quick resume drops running downloads
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:244`
- **Score:** 8 (Blocking)
- **What:** `pauseDownloads()` only cancels the tasks. The cancel is settled later in `requeueIfPaused`, which reads `isPaused` when the `CancellationError` arrives, not when the cancel was made.
- **Why:** Say `resumeDownloads()` runs before the cancelled transfers reach the actor. Then `isPaused` is false, so each paused download takes the `else` branch: the code releases its space and does not queue it again. The download disappears and its state goes to `.notDownloaded`. For the same reason, `cancelDownload` on a row that is being paused puts the download back in the queue, so the cancel has no effect.
- **Fix:**
```diff
     public func pauseDownloads() {
         guard !isPaused else { return }
         isPaused = true
-        for entry in active.values {
-            entry.task.cancel()
-        }
+        for entry in active.values.sorted(by: { $0.item.queuedAt > $1.item.queuedAt }) {
+            entry.task.cancel()
+            queue.pushFront(entry.item)
+        }
+        active = [:]
+        persist()
         publish()
     }
```
After this change, `requeueIfPaused` only releases the space of a download that is still in `active`.

### Download path ignores sign-out across its awaits
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:28`
- **Score:** 8 (Blocking)
- **What:** `download(_:)` does not record `generation` before `try await makeRoom(for:)`, and `makeRoom` does not check it after `await files.remove`. `downloadAll` (line 111) also keeps looping after a sign-out. This breaks the class contract: "Work compares it with the value it started under after each `await`."
- **Why:** If one account signs out during this work, the remaining calls throw `unknownEpisode`, and `downloadAll` writes `failures` entries into the empty state. These entries are not cleared at the next sign-in, so they show up as `failedDownloadCount` for the next account. If another account signs in, `makeRoom` can remove that account's played downloads and queue an episode that the first account asked for.
- **Fix:** Capture `let gen = try currentGeneration()` at the start of `download`, call `try ensureCurrent(gen)` after each `await` in `download` and `makeRoom`, and stop `downloadAll` on `LibraryError.signedOut`.

### Failed move-in leaves a record with no file
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:213`
- **Score:** 7 (Should-fix)
- **What:** `finish` sets `downloads[episodeID] = record` and adds to `usedBytes` (line 205) before `files.moveIn`. When `moveIn` throws, the catch only sets `failures[episodeID]`. It keeps the record and does not discard the staged file.
- **Why:** `downloadState` checks `downloads` first, so the episode shows `.downloaded` and the failure never shows. `localFile(for:)` returns a URL to a missing file, and the next `persist()` saves the bad record. Because `isIdle` is false, the episode cannot be downloaded again until the user removes it.
- **Fix:** In the catch, remove the record, take its `byteCount` back out of `usedBytes`, and `await files.discard(file.location)`. Better: add the record only after `moveIn` succeeds, and check the token and generation again.

### Rejected resume data is sent again on every retry
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:228`
- **Score:** 7 (Should-fix)
- **What:** `fail` changes `resumeData[episodeID]` only for `DownloadError.interrupted(data?)`. After `DownloadError.resumeRejected`, the rejected data stays, and `start` sends it again at line 165.
- **Why:** Every retry of that episode makes the downloader resume from data the server rejects (412/416), so the episode fails with `.fileChanged` each time, until the app restarts or the user unsubscribes.
- **Fix:**
```diff
         if case DownloadError.interrupted(let data?) = error {
             resumeData[episodeID] = data
+        } else if case DownloadError.resumeRejected = error {
+            resumeData[episodeID] = nil
         }
```

### Cancel and pause discard the transfer's resume data
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:176`
- **Score:** 5 (Should-fix)
- **What:** The doc comment on `cancelDownload` says "A running transfer keeps its resume data". But `URLSessionEpisodeDownloader.translate` turns `.cancelled` into `CancellationError` before it reads `downloadTaskResumeData` (`EpisodeDownloader.swift:101`). The `catch is CancellationError` path also never stores resume data.
- **Why:** A paused or cancelled download starts again from byte 0. For a long episode on a cellular connection, all the data received before the pause is lost.
- **Fix:** Make the downloader produce resume data on cancel (`cancel(byProducingResumeData:)`) and keep it in `requeueIfPaused`, or remove the claim from the doc comments of `cancelDownload` and `pauseDownloads`.

### Each position save rewrites the whole library file
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:507`
- **Score:** 5 (Should-fix)
- **What:** `record(_:)` calls `persist()`, which encodes and writes the full `LibrarySnapshot` synchronously on the actor. The snapshot holds every episode of every subscription, with its `summary` text. `PlaybackProgressRecorder` saves a position every 15 seconds during playback.
- **Why:** A large library (many feeds with hundreds of episodes and long show notes) means writing several megabytes of JSON every 15 seconds. This uses battery, and while it runs it blocks every other `LibraryController` call, including the reloads the screens make.
- **Fix:** Keep positions in a separate small file, or wait a short time before `persist()` in `record(_:)` so that saves close together make one write.

### Typed address with a port and no scheme is rejected
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:59`
- **Score:** 3 (Nit)
- **What:** `trimmed.contains(":")` treats `example.com:8080/feed` as if it already has a scheme, so `URL(string:)` reads `example.com` as the scheme.
- **Why:** The normalizer then throws `invalidFeedURL` for a valid address that the user typed without `https://`.
- **Fix:** Add `https://` unless the text matches `^[A-Za-z][A-Za-z0-9+.-]*:` and the part before `:` is a known scheme (`http`, `https`, or one of `podcastSchemes`).
