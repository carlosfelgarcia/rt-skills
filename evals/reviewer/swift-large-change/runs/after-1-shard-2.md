### Feed URL extension names the audio file with no audio check
- **Where:** `Sources/EarshotKit/Models/Episode.swift:25`
- **Score:** 7 (Should-fix)
- **What:** `fileExtension` uses any URL path extension of 1 to 4 characters before it reads the MIME type, so an enclosure such as `https://host/get.php?id=9` with `audio/mpeg` gets a `.php` extension. `DownloadFiles.fileName(for:)` (`DownloadFiles.swift:34`) then stores the downloaded file under that name.
- **Why:** AVFoundation uses the file extension to find the format of a local file, so the player cannot play a downloaded file named `….php`, `….aspx` or `….cfm`, and the download looks good in the library but does not play offline.
- **Fix:** Use the URL extension only when it is a known audio extension, and else use the MIME type.
```diff
-            let fromURL = url.pathExtension.lowercased()
-            if !fromURL.isEmpty, fromURL.count <= 4 {
-                return fromURL
-            }
+            let fromURL = url.pathExtension.lowercased()
+            let audioExtensions: Set<String> = ["mp3", "m4a", "mp4", "aac", "ogg", "oga", "opus", "wav", "flac"]
+            if audioExtensions.contains(fromURL) {
+                return fromURL
+            }
```

### A last attempt in the future stops automatic refresh
- **Where:** `Sources/EarshotKit/Library/RefreshSchedule.swift:43`
- **Score:** 7 (Should-fix)
- **What:** `isDue` compares `lastAttemptAt + wait` with `date` and does not check for a `lastAttemptAt` later than `date`. That happens when the device clock was set ahead during a refresh and then set back.
- **Why:** `refreshAll()` (`LibraryController.swift:260`) skips the feed until the wrong future date is reached, which can be months later. No new episodes come in and nothing shows an error; only pull to refresh still works.
- **Fix:** Treat an attempt time later than `date` as due.
```diff
     public func isDue(_ subscription: Subscription, at date: Date) -> Bool {
-        guard let next = nextRefresh(of: subscription) else {
+        guard let next = nextRefresh(of: subscription),
+              let lastAttempt = subscription.lastAttemptAt, lastAttempt <= date else {
             return true
         }
         return next <= date
     }
```

### `lastAttemptAt` doc says start, but the end is written
- **Where:** `Sources/EarshotKit/Models/Subscription.swift:16`
- **Score:** 3 (Nit)
- **What:** The comment says `lastAttemptAt` is "The start of the last refresh". But `apply` (`LibraryController.swift:283`), `markFresh` (`:307`) and `recordRefreshFailure` (`:315`) all set it to `now()` after the fetch and its retries are done.
- **Why:** A reader who reasons about `RefreshSchedule` waits from this comment gets the wrong time base.
- **Fix:** Change the comment to "When the last refresh ended, whatever its result."

## Await tables

None of the files in my scope (`DownloadQueue.swift`, `EvictionPlanner.swift`, `RefreshSchedule.swift`, and the `Models/` files) adds or changes an async function with a body. All of them hold only value types and synchronous functions.
