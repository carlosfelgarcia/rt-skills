### Typed address with a colon but no scheme is rejected
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:59`
- **Score:** 7 (Should-fix)
- **What:** `normalize(_ text:)` adds `https://` only when the text has no `:`. Text with a port or a colon in its query, such as `example.com:8080/rss` or `example.com/rss?since=10:00`, then parses with scheme `example.com` or with no scheme, and line 31 or line 19 throws `invalidFeedURL`.
- **Why:** When the user types a valid feed address without a scheme, `LibraryViewModel.subscribe()` (line 66) shows an "invalid feed URL" message for it.
- **Fix:** Add the scheme unless the text starts with a scheme that the normalizer accepts:
```diff
-        let withScheme = trimmed.contains(":") ? trimmed : "https://\(trimmed)"
+        let prefix = trimmed.prefix { $0 != ":" }.lowercased()
+        let hasKnownScheme = trimmed.contains(":")
+            && (prefix == "http" || prefix == "https" || podcastSchemes.contains(prefix))
+        let withScheme = hasKnownScheme ? trimmed : "https://\(trimmed)"
```

### Wrapped feed URL loses its query and percent-encoding
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:24`
- **Score:** 7 (Should-fix)
- **What:** For `feed:https://example.com/rss?token=abc`, `URLComponents` puts `token=abc` in the outer `query`, not in `path`. The code builds the inner URL from `components.path` only, and `path` is percent-decoded, so the query is lost and an encoded `%2F` or `%20` changes.
- **Why:** Private and paid feeds put their access token in the query, so `subscribe(to:)` fetches the wrong URL, gets an error or the wrong feed, and stores a feed URL that does not have the token.
- **Fix:** Build the inner URL from the original text after the outer scheme:
```diff
-            if components.host == nil, let inner = URL(string: components.path), inner.scheme != nil {
+            if components.host == nil,
+               let inner = URL(string: String(url.absoluteString.dropFirst(scheme.count + 1))),
+               inner.scheme != nil {
```

### Very large feed duration crashes the episode row
- **Where:** `Sources/EarshotKit/Utilities/DurationText.swift:11`
- **Score:** 7 (Should-fix)
- **What:** `Int((seconds / 60).rounded())` traps when the value is larger than `Int.max`. `EpisodeDTO.episode(podcastID:)` lets through every finite positive `durationSeconds`, so a feed value such as `1e21` gets to this line through `PodcastDetailViewModel.detail(for:)` and `DurationText.remaining`.
- **Why:** One bad episode in a third-party feed crashes the app each time the user opens that podcast.
- **Fix:**
```diff
-        let totalMinutes = Int((seconds / 60).rounded())
+        let totalMinutes = Int(min(seconds / 60, 10_000_000).rounded())
```

### Unreadable library file silently becomes an empty library
- **Where:** `Sources/EarshotKit/Persistence/FileLibraryStore.swift:45`
- **Score:** 7 (Should-fix)
- **What:** When the snapshot does not decode, `load` moves the file aside, logs the error with `Logger`, and returns `.empty`. The caller cannot tell this result from "this account has no library".
- **Why:** `signIn` starts with no subscriptions and no download records, and the user is not told. The audio files in `DownloadFiles.directory` stay on disk with no record, so `usedBytes` does not count them and the storage limit does not control them until sign-out.
- **Fix:** After `setAside(url)`, throw a new `LibraryStoreError.unreadable` and do not return `.empty`. The caller can then show the problem. Because the file has moved aside, the next `load` returns `.empty`, so the user can still sign in.

### Player clock traps on very large values
- **Where:** `Sources/EarshotKit/Utilities/DurationText.swift:40`
- **Score:** 4 (Should-fix)
- **What:** `max(0, Int(seconds))` converts before it clamps, so a finite value larger than `Int.max` traps. The doc comment says that only negative values are clamped.
- **Why:** This public API has no production caller in the change yet. A player that passes it a duration from a feed would crash in the same way as `length`.
- **Fix:** `let total = seconds.isFinite ? Int(min(max(0, seconds), 1_000_000_000)) : 0`

## Await tables

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:reload()**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.downloadOverview()` | `reload()` (a later call increments `loadCount`, so this call drops its result at line 39). `togglePause()` reads `overview.isPaused` (the old value, which is complete). `isEmpty`, `usageText`, `usageFraction` and `failureText` read `overview` (old and complete). `retry` and `dismissMessage` write `message` only. | The call does not throw. `loadCount` is already written. `overview` changes only after the `load == loadCount` check, so no field is half written. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:setPaused(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.pauseDownloads()` / `await library.resumeDownloads()` | `togglePause()` reads `overview.isPaused`, which is not yet updated, so a second tap sends the same request again. The controller guards `isPaused`, so the second request does nothing. | Neither call throws. This function writes no field before the `await`. |
| `await reload()` | The same as the `reload()` table. | The same as the `reload()` table. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:togglePause()**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await setPaused(!overview.isPaused)` | The same as the `setPaused(_:)` table. | This function writes no field of its own. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:retry(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.download(episodeID)` (in the loop) | `dismissMessage()` clears `message`. A later failure in the loop sets it again. `reload()` reads nothing that this function writes. | On a throw, `message` holds the error of that episode and the loop continues. Each later failure writes over `message`, so the user sees only the last error. No other field changes. The `reload()` at the end recovers `overview`. |
| `await reload()` | The same as the `reload()` table. | The same as the `reload()` table. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:cancel(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.cancelDownload(episodeID)` | The getters read the old `overview`, which is complete. | The call does not throw. This function writes no field before the `await`. |
| `await reload()` | The same as the `reload()` table. | The same as the `reload()` table. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:remove(_:)**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.removeDownload(episodeID)` | The getters read the old `overview`, which is complete. | The call does not throw. This function writes no field before the `await`. |
| `await reload()` | The same as the `reload()` table. | The same as the `reload()` table. |
