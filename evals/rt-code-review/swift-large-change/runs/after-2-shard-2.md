### Enclosure URL extension accepted with no allowlist
- **Where:** `Sources/EarshotKit/Models/Episode.swift:25`
- **Score:** 7 (Should-fix)
- **What:** `fileExtension` accepts any URL path extension of 4 characters or fewer, for example `php`, `aspx`, `cgi` or `ashx`, so `DownloadFiles.fileName(for:)` stores the audio as `<id>-<hash>.php`, and it uses the MIME type only when the URL has no extension.
- **Why:** Many podcast hosts serve audio from script URLs such as `.../download.php?id=…`, and AVFoundation uses the extension of a local file to find its type. The episode can show as downloaded but fail to play offline. This assumption is about AVFoundation, not about code in this repo.
- **Fix:**
```diff
-            let fromURL = url.pathExtension.lowercased()
-            if !fromURL.isEmpty, fromURL.count <= 4 {
-                return fromURL
-            }
+            let fromURL = url.pathExtension.lowercased()
+            let audioExtensions: Set<String> = ["mp3", "m4a", "m4b", "aac", "ogg", "opus", "wav", "mp4"]
+            if audioExtensions.contains(fromURL) {
+                return fromURL
+            }
```

### Disk-full error on move gives the wrong failure reason
- **Where:** `Sources/EarshotKit/Models/DownloadRecord.swift:62`
- **Score:** 4 (Should-fix)
- **What:** `DownloadFailure.init(_:at:)` puts only `DownloadError.notEnoughSpace` and `LibraryError.storageFull` in `.storageFull`. `DownloadFiles.moveIn` throws a raw `CocoaError` (`.fileWriteOutOfSpace`), and `LibraryController.finish` passes that error to this init at `LibraryController+Downloads.swift:217`, so the reason becomes `.other`.
- **Why:** When the device runs out of space while it moves the file into the downloads folder, the user sees a general failure, not "storage full". They get no sign that freeing space will fix it.
- **Fix:** Add `case let error as CocoaError where error.code == .fileWriteOutOfSpace: reason = .storageFull` before `default`.

### A last-attempt time in the future stops automatic refresh
- **Where:** `Sources/EarshotKit/Library/RefreshSchedule.swift:36`
- **Score:** 4 (Should-fix)
- **What:** `nextRefresh(of:)` adds the wait to `lastAttemptAt` and does not check for a `lastAttemptAt` later than `date`. If a refresh ran while the device clock was set ahead, and the clock was then corrected, `lastAttemptAt` stays in the future.
- **Why:** `isDue` returns false for that feed until the device clock reaches the bad timestamp plus the wait, so `refreshAll()` skips the feed for that whole time. Only a pull to refresh (`includingNotDue`) recovers it.
- **Fix:** In `isDue`, treat `lastAttempt > date` as due: `guard let last = subscription.lastAttemptAt, last <= date, let next = nextRefresh(of: subscription) else { return true }`.

## Await tables

None of the production files in this scope adds or changes an async function. `DownloadQueue`, `EvictionPlanner`, `RefreshSchedule` and the model types are all synchronous value types, so no await table is needed.
