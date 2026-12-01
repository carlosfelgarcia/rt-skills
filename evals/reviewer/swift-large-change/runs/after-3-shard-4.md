### Wrapped feed URL loses its query string
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:24`
- **Score:** 7 (Should-fix)
- **What:** For `feed:https://host/rss?auth=abc`, `URLComponents` puts `auth=abc` in `components.query`. The code builds the inner URL from `components.path` alone, and that path is also percent-decoded, so the query is lost and `%3F`/`%2F` turn into real `?`/`/`.
- **Why:** A private feed opened from a `feed:` link is saved under a URL without its token or with a changed path. The subscription then fails, or it points at the wrong feed.
- **Fix:** Unwrap from the original text, not from the decoded path.
```diff
-            if components.host == nil, let inner = URL(string: components.path), inner.scheme != nil {
+            let wrapped = String(url.absoluteString.dropFirst(scheme.count + 1))
+            if components.host == nil, let inner = URL(string: wrapped), inner.scheme != nil {
```

### Very large feed duration crashes the episode list
- **Where:** `Sources/EarshotKit/Utilities/DurationText.swift:11`
- **Score:** 7 (Should-fix)
- **What:** `Int((seconds / 60).rounded())` traps when the value is larger than `Int.max`. `EpisodeDTO.episode(podcastID:)` lets through any finite positive `duration_seconds` (for example `1e300`). `PodcastDetailViewModel` line 160 calls `DurationText.remaining`, which calls `length(duration)`.
- **Why:** One bad duration in a feed crashes the app each time the podcast screen opens. The episode is saved in the snapshot, so the crash comes back after every relaunch.
- **Fix:** Reject lengths that are too large before the conversion.
```diff
-        guard seconds.isFinite, seconds > 0 else {
+        guard seconds.isFinite, seconds > 0, seconds < 1_000_000_000 else {
```

### Failed file removal leaves an uncounted orphan file
- **Where:** `Sources/EarshotKit/Persistence/DownloadFiles.swift:104`
- **Score:** 7 (Should-fix)
- **What:** `remove(_:)` only logs a file it cannot remove. Its callers (`removeDownload` at `LibraryController+Downloads.swift:56-59` and `makeRoom` at lines 136-141) have already removed the `DownloadRecord` and subtracted its bytes from `usedBytes`.
- **Why:** The file stays on disk with no record and no byte count. No later call removes it before sign-out, because `totalByteCount()` has no caller. Downloads can then use more space than the storage limit, and nothing tells the user.
- **Fix:** Return the names that could not be removed. The controller can then keep their records, or a launch-time sweep can remove files that no `DownloadRecord` names.

### Typed host with a port is read as a scheme
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:59`
- **Score:** 4 (Should-fix)
- **What:** `trimmed.contains(":")` is true for `example.com:8080/rss` and for `example.com/rss?t=10:00`, so no `https://` is added. `URL(string:)` then reads `example.com` as a scheme, or finds no scheme, and `normalize(_ url:)` throws `invalidFeedURL`.
- **Why:** The user gets "invalid feed URL" for a valid address and is not told why.
- **Fix:** Add `https://` unless the text starts with a scheme, as in `trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:(//)?[^0-9]", options: .regularExpression) != nil`, or check for `://` and the known podcast schemes.

### Date formats ignore the calendar's time zone
- **Where:** `Sources/EarshotKit/Utilities/RelativeDateText.swift:15`
- **Score:** 4 (Should-fix)
- **What:** `Date.FormatStyle(locale:calendar:)` (lines 15 and 18) uses the default `timeZone: .autoupdatingCurrent`. The day checks use `calendar.timeZone`.
- **Why:** When a caller passes a calendar in a different time zone, a date near midnight can be called "Yesterday" by the check but print with the weekday or day of the next or previous day.
- **Fix:** Pass `timeZone: calendar.timeZone` to both `Date.FormatStyle` initializers.

### Player clock traps on very large values
- **Where:** `Sources/EarshotKit/Utilities/DurationText.swift:40`
- **Score:** 4 (Should-fix)
- **What:** `Int(seconds)` traps for a finite value larger than `Int.max`. The doc comment says only that negative values clamp to 0.
- **Why:** A player that shows a bad feed duration with this function crashes.
- **Fix:** `let total = seconds.isFinite ? Int(min(max(0, seconds), 1_000_000_000)) : 0`.

## Await tables

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:reload**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.downloadOverview()` (line 38) | `reload` from the `start` task, `setPaused`, `retry`, `cancel` or `remove` increments `loadCount`. The `isEmpty`, `usageText`, `usageFraction` and `pauseButtonTitle` getters read `overview`, which is still the whole earlier value. `togglePause` reads `overview.isPaused`. | No throw. When a newer reload has started, `guard load == loadCount` drops the stale result and `overview` stays unchanged. The newer reload writes it. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:setPaused**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.pauseDownloads()` / `await library.resumeDownloads()` (lines 61, 63) | Everything listed under `reload`. It writes no field before this `await`. | No throw. No field is written. |
| `await reload()` (line 65) | Same as `reload`. | Same as `reload`. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:togglePause**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await setPaused(!overview.isPaused)` (line 69) | Same as `setPaused`. The value is read once, before the call. | Same as `setPaused`. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:retry**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.download(episodeID)` (line 76) | `dismissMessage` writes `message = nil`. A second `retry` can also write `message`. The `reload` callers are the same as under `reload`. | On a throw, `message` gets the newest error and the loop goes on. An earlier error in the same call is overwritten. The user clears it with `dismissMessage`. No other field is written. |
| `await reload()` (line 81) | Same as `reload`. | Same as `reload`. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:cancel**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.cancelDownload(episodeID)` (line 85) | Same as `reload`. It writes no field before this `await`. | No throw. No field is written. |
| `await reload()` (line 86) | Same as `reload`. | Same as `reload`. A running transfer settles later and publishes, and the `start` task reloads then. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:remove**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.removeDownload(episodeID)` (line 90) | Same as `reload`. It writes no field before this `await`. | No throw. No field is written. |
| `await reload()` (line 91) | Same as `reload`. | Same as `reload`. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:start (Task body)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.updates()` and `for await` (line 23) | `stop` cancels the task and sets `observation` to nil. The other entry points are the same as under `reload`. | No throw. When `self` is gone, the loop returns. |
| `await self.reload()` (line 25) | Same as `reload`. | Same as `reload`. |
