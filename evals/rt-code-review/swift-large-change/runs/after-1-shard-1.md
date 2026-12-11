### Failed position upload blocks every later upload
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:392`
- **Score:** 8 (Blocking)
- **What:** When `retry.run` throws in `sendPendingPositions` (for example, the device is offline), the function exits and never sets `positionUpload = nil`. The property keeps a task that has already finished with an error.
- **Why:** After that, `schedulePositionUpload` stops at its `guard positionUpload == nil` line on every call, so no position goes to the server again until sign-out or relaunch. Also, `uploadPendingPositions()` returns the same old error at once. One network failure silently stops playback position sync for the rest of the session.
- **Fix:**
```diff
-        try await retry.run { [client] in
-            try await client.uploadPositions(Array(batch.values))
-        }
-        try ensureCurrent(gen)
+        do {
+            try await retry.run { [client] in
+                try await client.uploadPositions(Array(batch.values))
+            }
+        } catch {
+            if gen == generation { positionUpload = nil }
+            throw error
+        }
+        try ensureCurrent(gen)
```

### Refresh writes back a stale subscription after its await
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:246`
- **Score:** 8 (Blocking)
- **What:** `refresh` reads `subscription` before `await retry.run { fetchFeed }`. After the await, `apply(feed, etag:, to: subscription)` writes that old copy into `subscriptions[subscription.id]` and adds the episodes, and nothing checks again that the subscription still exists.
- **Why:** If `unsubscribe(from:)` finishes while the fetch is in flight, the refresh adds the podcast and its episodes back. It persists them, and it can start auto-downloads, but the server no longer has the subscription. If `setAutoDownload` runs during the fetch, the refresh reverts it.
- **Fix:** After `try ensureCurrent(gen)`, do `guard let current = subscriptions[podcastID] else { return }` and pass `current` to `apply`, not the copy from before the await.

### A 304 refresh does not clear the failure state
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:305`
- **Score:** 8 (Blocking)
- **What:** `markFresh` sets only `lastAttemptAt` and `lastRefreshedAt`. Unlike `apply`, it does not reset `consecutiveFailures` to 0 or `lastError` to nil, but `Subscription` documents both as describing failures "since the last one that succeeded".
- **Why:** This path is common. A feed fails while the device is offline, and when the device is back online the server answers 304 with the etag it kept. The podcast keeps showing the old error, and `RefreshSchedule` keeps backing off (up to 24 h) on a feed that works.
- **Fix:**
```diff
         subscription.lastRefreshedAt = date
+        subscription.consecutiveFailures = 0
+        subscription.lastError = nil
         subscriptions[podcastID] = subscription
```

### Download record is committed before its file is moved
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:205`
- **Score:** 7 (Should-fix)
- **What:** `finish` sets `downloads[episodeID]` and `usedBytes`, and publishes, before `await files.moveIn`. When `moveIn` throws, the catch adds a failure but keeps the record and the counted bytes, and does not discard the staged file.
- **Why:** During the await, `localFile(for:)` returns a URL for a file that is not there yet. After a failed move, the episode shows `.downloaded` because `downloadState` checks `downloads` before `failures`. The next `persist()` saves this phantom record. It points to a missing file, the user cannot download the episode again because `isIdle` is false, and the temp file leaks.
- **Fix:** Move the file first. After the await, check again that `account` and `episodes[episodeID]` are still there (if not, call `files.remove([fileName])`). Only then write the record and `usedBytes`. If the move fails, call `files.discard(file.location)` and record the failure without a record.

### Pause then quick resume drops the downloads that were running
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:244`
- **Score:** 7 (Should-fix)
- **What:** `requeueIfPaused` reads `isPaused` when the cancelled task settles, not when the task was cancelled.
- **Why:** If `resumeDownloads()` runs before the cancelled tasks throw (`togglePause` twice quickly), `isPaused` is false again. Each stopped download then loses its reservation and is neither queued nor failed, so it disappears silently. Also, `cancelDownload` followed by `pauseDownloads` before the task settles puts the cancelled download back in the queue.
- **Fix:** Record why each task was cancelled (for example, a `requeueOnCancel` flag on `ActiveDownload` that `pauseDownloads` sets), and decide in `requeueIfPaused` from that flag, not from `isPaused`.

### Rejected resume data is kept and sent again on every retry
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:227`
- **Score:** 7 (Should-fix)
- **What:** `fail` writes `resumeData` only for `.interrupted(data?)` and never clears it. After `DownloadError.resumeRejected`, the old data stays in `resumeData[episodeID]`, and `start` sends it again.
- **Why:** Once the server's file changes after an interrupted transfer (dynamic ad insertion does this often), every retry fails with `resumeRejected`. The episode cannot be downloaded again until unsubscribe or sign-out.
- **Fix:**
```diff
-        if case DownloadError.interrupted(let data?) = error {
-            resumeData[episodeID] = data
-        }
+        if case DownloadError.interrupted(let data?) = error {
+            resumeData[episodeID] = data
+        } else if case DownloadError.resumeRejected = error {
+            resumeData[episodeID] = nil
+        }
```

### Sign-out removes files even when the library file remains
- **Where:** `Sources/EarshotKit/Library/LibraryController.swift:122`
- **Score:** 7 (Should-fix)
- **What:** When `store.removeAll(for:)` throws, the error is only logged, and `files.removeAll()` then deletes every downloaded file.
- **Why:** The saved snapshot still lists `downloads`. On the next sign-in of that account, `restore` brings back records for missing files: `localFile` returns dead URLs, `usedBytes` counts bytes that are gone, and `isIdle` stops new downloads of those episodes. No later call fixes this.
- **Fix:** When the store removal fails, keep the files. Or, in `restore`, drop download records whose file does not exist (`DownloadFiles` can check), and compute `usedBytes` again.

### downloadAll records failures after sign-out or unsubscribe
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:116`
- **Score:** 6 (Should-fix)
- **What:** `downloadAll` does not check the generation. It writes a `DownloadFailure` for every error, including `unknownEpisode` and `signedOut` when the episode or the account left during an eviction await in `makeRoom`.
- **Why:** `failures` then holds IDs that are not in the library, and `makeStatus` counts them in `failedDownloadCount` (their `downloadState` is `.failed`). That count can carry into the next account's status, because `signIn` does not reset `failures`. If an episode ID repeats, the next account can even get a download queued.
- **Fix:** Take `gen` at entry and `break` when `gen != generation`. Record a failure only when `episodes[id] != nil`.

### cancelDownload doc says resume data is kept, but it is not
- **Where:** `Sources/EarshotKit/Library/LibraryController+Downloads.swift:40`
- **Score:** 4 (Should-fix)
- **What:** The doc says "A running transfer keeps its resume data", but a cancelled task ends in `requeueIfPaused`, which stores no resume data. `URLSessionEpisodeDownloader.translate` turns `.cancelled` into a plain `CancellationError` before it reads any resume data.
- **Why:** Callers and the user expect a cancelled or paused episode to continue where it stopped, but it starts again from zero.
- **Fix:** Correct the doc, or make the downloader produce resume data on cancel and store it in `requeueIfPaused`.

## Await tables

**Sources/EarshotKit/Library/LibraryController.swift:signOut**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.removeAll()` (124) | `signIn` can run on the reset state and start the new account's queue. Readers see `account == nil` and empty state, which is consistent. | It does not throw. If `store.removeAll` failed before it, the snapshot keeps download records for deleted files, and no call recovers them (finding). |

**Sources/EarshotKit/Library/LibraryController.swift:subscribe**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { fetchFeed }` (140) | Everything. Another `subscribe` of the same URL is handled by the `subscriptions[feed.podcastID] == nil` check after the await. | It throws before any write, so no state changes. |
| `retry.run { addSubscription }` (146) | Same as above. `signOut` is caught by `ensureCurrent(gen)`. | It throws before any local write. The server has nothing, or already has the subscription (an idempotent add is assumed), so a retry recovers. |

**Sources/EarshotKit/Library/LibraryController.swift:unsubscribe**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { removeSubscription }` (173) | `refresh` can add episodes or queue downloads for this podcast; they are removed afterwards because the loop runs after the await. A `refresh` that is already fetching writes the subscription back after this function ends (finding). | It throws before any local write. Local state is unchanged, and the user can retry. |
| `files.remove(removedFiles)` (197) | Readers see a consistent state with the records already removed. | It does not throw. |

**Sources/EarshotKit/Library/LibraryController.swift:refresh**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `retry.run { fetchFeed }` (229) | `unsubscribe` removes the subscription and `setAutoDownload` changes it, but `apply` then writes back the copy from before the await (finding). Readers see `refreshing` containing the ID, which is intended. | On error, `recordRefreshFailure` and the `defer` clear `refreshing`. A later refresh recovers. |
| `downloadAll(added)` (249) | Everything. Each `download` checks again after its own await. | It does not throw. Failures go to `failures`, including stale ones (finding). |

**Sources/EarshotKit/Library/LibraryController.swift:refreshAll**
No stored state: it only calls `refresh`, which is covered above.

**Sources/EarshotKit/Library/LibraryController.swift:markPlayed**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `removeDownload(episodeID)` (348) | It runs after `record`, which is complete. | It does not throw. |

**Sources/EarshotKit/Library/LibraryController.swift:uploadPendingPositions**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `positionUpload?.value` (360) | `savePosition` adds positions that go with the next upload. | It rethrows the task's error. A failed task stays in `positionUpload` forever (finding). |

**Sources/EarshotKit/Library/LibraryController.swift:sendPendingPositions**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `Task.sleep(for:)` (384) | `savePosition` and `record` add to `pendingPositions`, which the batch reads after the sleep. `schedulePositionUpload` sees `positionUpload` is not nil and skips. | Cancellation comes only from `signOut`, and `resetState` has already cleared `positionUpload`. |
| `retry.run { uploadPositions }` (392) | `savePosition` changes `pendingPositions`, and the `== position` check handles that. | On error, `positionUpload` keeps the failed task and nothing clears it, so all later scheduling is blocked (finding). |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:download**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `makeRoom(for:)` (28) | Another `download` of the same episode, `unsubscribe`, or `signOut`. The `episodes[episodeID] != nil, isIdle` check after the await covers them. | On `storageFull`, the evicted records are already removed and persisted, which is consistent. Nothing is reserved. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:removeDownload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.remove` (59) | `download` of the same episode sees it as idle and can queue it. The remove is sent to `DownloadFiles` before any `moveIn`. | It does not throw. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:downloadAll**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `download(id)` (114) | `signOut` and `unsubscribe` can remove the episodes or the account; the loop does not stop. | Every error is written to `failures`, including `unknownEpisode` and `signedOut`, and nothing removes those entries (finding). |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:makeRoom**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.remove(victims)` (141) | Another `download` can take the freed bytes. The `while` condition checks again after the await. | It does not throw. If the loop later throws `storageFull`, the evictions so far stay, and they are persisted and consistent. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:runDownload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `downloader.download` (174) | `pauseDownloads`, `resumeDownloads`, `cancelDownload`, `unsubscribe` and `signOut`. On cancel, the settle reads `isPaused` at that later time, not when the task was cancelled (finding). | `fail` keeps stale `resumeData` after `resumeRejected` (finding). Otherwise it releases the reservation and records the failure, and `download` recovers. |
| `finish(...)` (175) | The same entry points. `finish` checks the token. | See `finish`. |

**Sources/EarshotKit/Library/LibraryController+Downloads.swift:finish**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `files.discard` (186, 194) | Everything. No state is written. | It does not throw. |
| `files.moveIn` (213) | `localFile(for:)` and `downloadState` read a record for a file that has not been moved yet. `signOut` can run `removeAll` before or after the move. | On throw, the record and `usedBytes` stay, the failure is hidden behind `.downloaded`, and the staged file leaks. No call recovers this (finding). |
