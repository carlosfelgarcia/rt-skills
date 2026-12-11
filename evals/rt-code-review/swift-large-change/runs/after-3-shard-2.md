### Short non-audio URL extension used for the file name
- **Where:** `Sources/EarshotKit/Models/Episode.swift:25`
- **Score:** 6 (Should-fix)
- **What:** `fileExtension` uses any URL path extension of 1 to 4 characters, with no check that it names audio. An enclosure URL such as `https://host/download.php?id=7` or `.../file.ashx` therefore gives `php` or `ashx`, and the MIME type `audio/mpeg` is not used.
- **Why:** `DownloadFiles.fileName(for:)` stores the audio under that extension (`"\(cleaned)-\(hash).\(episode.enclosure.fileExtension)"`). Assuming the player uses the extension to find the type of a local file, as AVFoundation does, the downloaded episode cannot play from the device. A download that looks good then fails, and the user gets no error.
- **Fix:** Use the URL extension only when it is a known audio extension. Otherwise use the MIME type.
```diff
-            if !fromURL.isEmpty, fromURL.count <= 4 {
+            let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "ogg", "opus", "mp4", "wav", "flac"]
+            if audioExtensions.contains(fromURL) {
                 return fromURL
             }
```

### A last attempt in the future stops automatic refresh
- **Where:** `Sources/EarshotKit/Library/RefreshSchedule.swift:43`
- **Score:** 4 (Should-fix)
- **What:** `isDue` returns `next <= date` with no check for a `lastAttemptAt` that is later than `date`. This occurs when the device clock was fast at the last refresh and was then corrected.
- **Why:** If the clock was days or months fast, the feed does not refresh automatically until the real time passes the wrong `lastAttemptAt` plus the wait. Only a pull to refresh (`includingNotDue`) gets new episodes during that period.
- **Fix:** Treat a last attempt in the future as due.
```diff
     public func isDue(_ subscription: Subscription, at date: Date) -> Bool {
-        guard let next = nextRefresh(of: subscription) else {
+        guard let last = subscription.lastAttemptAt, last <= date,
+              let next = nextRefresh(of: subscription) else {
             return true
         }
```

### `lastAttemptAt` doc says start, code writes the end
- **Where:** `Sources/EarshotKit/Models/Subscription.swift:16`
- **Score:** 3 (Nit)
- **What:** The doc says "The start of the last refresh, whatever its result". But `apply`, `markFresh` and `recordRefreshFailure` in `LibraryController.swift` (lines 283, 307, 315) all set it to `now()` after the fetch `await`, which is the end of the attempt.
- **Why:** A reader who thinks the field marks the start gets the `RefreshSchedule` timing wrong by the length of the fetch and its retries.
- **Fix:** Change the doc to "The end of the last refresh attempt, whatever its result."

## Await tables

No async functions in scope. The production files in my scope (`DownloadQueue`, `EvictionPlanner`, `RefreshSchedule` and the `Models` files) add or change no `async` function with a body.
