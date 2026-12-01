### `feed:` link loses the query of the URL inside it
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:24`
- **Score:** 7 (Should-fix)
- **What:** The code builds the inner URL of `feed:https://host/rss?key=1` from `components.path`. That property holds only the decoded path, so the inner URL loses its query, and escapes such as `%3F` or `%20` are decoded before `URL(string:)` parses the text again.
- **Why:** A private feed link with its token in the query, such as `feed:https://host/rss?auth=abc`, is saved and fetched as `https://host/rss`. The account then subscribes to a different feed or gets an error, and the user sees no reason for it.
- **Fix:** Build the inner URL from the raw text after the first `:`, not from the parsed path.
```diff
-            if components.host == nil, let inner = URL(string: components.path), inner.scheme != nil {
+            let raw = url.absoluteString
+            if components.host == nil,
+               let colon = raw.firstIndex(of: ":"),
+               let inner = URL(string: String(raw[raw.index(after: colon)...])),
+               inner.scheme != nil {
                 return try normalize(inner)
             }
```

### Typed address with a port or colon and no scheme is rejected
- **Where:** `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift:59`
- **Score:** 7 (Should-fix)
- **What:** Any text that contains a `:` is treated as text that already has a scheme. So `example.com:8080/rss` parses with the scheme `example.com`, and `example.com/rss?t=10:00` parses with no scheme. Both then throw `invalidFeedURL` at line 31 or line 19.
- **Why:** The doc comment says "Text with no scheme is read as an HTTPS address", but `LibraryViewModel` (line 66) rejects these valid addresses that users type.
- **Fix:** Add `https://` unless the text starts with a scheme that the normalizer accepts.
```diff
-        let withScheme = trimmed.contains(":") ? trimmed : "https://\(trimmed)"
+        let scheme = URL(string: trimmed)?.scheme?.lowercased()
+        let known = scheme.map { podcastSchemes.contains($0) || $0 == "http" || $0 == "https" } ?? false
+        let withScheme = known || trimmed.contains("://") ? trimmed : "https://\(trimmed)"
```

### Very large episode duration crashes the episode list
- **Where:** `Sources/EarshotKit/Utilities/DurationText.swift:11`
- **Score:** 7 (Should-fix)
- **What:** `Int((seconds / 60).rounded())` traps when `seconds` is finite but more than about 5.5e20. `LibraryDTOs.swift:48` accepts any finite positive `durationSeconds` from the server, and the server reads that value from a feed.
- **Why:** One bad duration in a feed crashes the app each time `PodcastDetailViewModel` (line 160) formats that episode's row.
- **Fix:** Clamp before the conversion.
```diff
-        guard seconds.isFinite, seconds > 0 else {
+        guard seconds.isFinite, seconds > 0, seconds < 1_000_000_000 else {
             return nil
         }
```

### Corrupt library file leaves untracked audio files on disk
- **Where:** `Sources/EarshotKit/Persistence/FileLibraryStore.swift:45`
- **Score:** 7 (Should-fix)
- **What:** When the file does not decode, `load` moves it aside and returns `.empty`, and the caller cannot see that this happened. `LibraryController.signIn` then restores `usedBytes = 0` with no `downloads`, but the audio files stay in the `DownloadFiles` folder.
- **Why:** The space those files use is not counted against the storage limit, and no call removes them until sign-out. This failure is silent, and nothing recovers it.
- **Fix:** Throw a separate `LibraryStoreError` case after the file is moved aside, or return a flag, so that the controller can call `files.removeAll()` before it restores an empty library.

### "Updated" text mixes English and localized text
- **Where:** `Sources/EarshotKit/Utilities/RelativeDateText.swift:35`
- **Score:** 4 (Should-fix)
- **What:** The fixed English word "Updated" is put before the localized output of `RelativeDateTimeFormatter`, which follows `locale`. In the same way, `string(for:)` returns English "Today" and "Yesterday" but localized weekday names.
- **Why:** On a device with a locale that is not English, the text reads, for example, "Updated hace 5 min.", which is not a correct sentence in either language.
- **Fix:** Put the full phrase in a localized string, for example `String(localized: "Updated \(relative)", locale: locale)`. Or, if the app is English only, give the formatter a fixed `en` locale.

## Await tables

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:reload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `library.downloadOverview()` (l.38) | Another `reload` increments `loadCount`, so this call drops its old result at l.39. `setPaused`, `retry`, `cancel` and `remove` call the library and then `reload`. Views and `togglePause` read the previous `overview`, which is complete. `dismissMessage` writes only `message`. | No throwing branch. `loadCount` is already incremented and `overview` does not change, which is correct. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:setPaused**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `library.pauseDownloads()` / `library.resumeDownloads()` (l.61/63) | `togglePause` reads `overview.isPaused`, which can be stale. The controller ignores a pause or resume that repeats the current state. `reload` reads nothing local. | No throwing branch. No local write before the `await`. |
| `reload()` (l.65) | Same as the `reload` row. | No throwing branch. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:togglePause**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `setPaused(!overview.isPaused)` (l.69) | It reads `overview.isPaused` before the `await`. A second tap before `reload` finishes reads the same stale value and asks for the same state again, which the controller ignores. | No throwing branch. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:retry**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `library.download(episodeID)` (l.76) | A second `retry` for the same IDs can run, but `download` does nothing for an episode that is not idle. `dismissMessage` clears `message`, and a later error in this loop can set it again. | A thrown error sets `message` to the last error, and an earlier error message is overwritten. The loop continues, and `reload` at l.81 refreshes `overview`. |
| `reload()` (l.81) | Same as the `reload` row. | No throwing branch. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:cancel**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `library.cancelDownload(episodeID)` (l.85) | Views read the previous `overview`. No local write before the `await`. | No throwing branch. |
| `reload()` (l.86) | Same as the `reload` row. | No throwing branch. |

**Sources/EarshotKit/ViewModels/DownloadsViewModel.swift:remove**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `library.removeDownload(episodeID)` (l.90) | Views read the previous `overview`. No local write before the `await`. | No throwing branch. |
| `reload()` (l.91) | Same as the `reload` row. | No throwing branch. |
