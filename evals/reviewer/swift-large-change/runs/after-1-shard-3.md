### Cancelled HTTP request is not reported as cancellation
- **Where:** `Sources/EarshotKit/Networking/HTTPClient.swift:20`
- **Score:** 7 (Should-fix)
- **What:** `send` translates only the offline `URLError` codes. When the task is cancelled, `session.data(for:)` throws `URLError(.cancelled)`, and that error goes to the caller unchanged, not as `CancellationError`. `URLSessionEpisodeDownloader.translate` does translate it.
- **Why:** In `LibraryController.refresh`, the check `if !(error is CancellationError)` (LibraryController.swift:234) is false for a cancelled pull to refresh or a cancelled `refreshAll` task group. So `recordRefreshFailure` runs: it increments `consecutiveFailures`, which makes `RefreshSchedule` wait longer before the next refresh, and it saves and shows "Couldn't update." for a feed that did not fail.
- **Fix:**
```diff
         } catch let error as URLError where Self.offlineCodes.contains(error.code) {
             throw APIError.offline
+        } catch let error as URLError where error.code == .cancelled {
+            throw CancellationError()
         }
```

### One episode with an empty audio URL fails the whole feed
- **Where:** `Sources/EarshotKit/Networking/LibraryDTOs.swift:39`
- **Score:** 6 (Should-fix)
- **What:** This assumes the server can pass on an empty or invalid enclosure URL from the source feed. `audioUrl` decodes as `URL?`, and `JSONDecoder` throws `dataCorrupted` for `"audio_url": ""` (it does not give nil). `decode` then throws `APIError.decoding` for the whole `FeedDTO`.
- **Why:** The doc comment of `feed(requestedURL:)` says that episodes with no usable audio are left out. But one bad item stops `subscribe` for that podcast and makes every `refresh` fail with `.invalidFeed`.
- **Fix:** Decode `audioUrl` as `String?` and in `episode(podcastID:)` use `guard let audioUrl = audioUrl.flatMap(URL.init(string:)), !id.isEmpty else { return nil }`.

### Empty artwork URL fails the whole feed
- **Where:** `Sources/EarshotKit/Networking/LibraryDTOs.swift:10`
- **Score:** 6 (Should-fix)
- **What:** This assumes the server can send `"artwork_url": ""` for a feed with no image. `artworkUrl: URL?` throws on an empty or invalid string, and does not become nil.
- **Why:** A missing artwork image, which is only cosmetic, makes `subscribe` and every `refresh` of that podcast fail with `APIError.decoding`.
- **Fix:** Decode `artworkUrl` as `String?` and map it with `URL(string:)` in `feed(requestedURL:)`, so that a bad value becomes `nil`.

### Plus sign in the feed URL is sent unencoded
- **Where:** `Sources/EarshotKit/Networking/Endpoint.swift:40`
- **Score:** 5 (Should-fix)
- **What:** This assumes the server decodes `+` as a space in a query, as form decoding does. `URLQueryItem` values that go through `append(queryItems:)` encode `&` and `=` but leave `+` as it is. A feed URL such as `https://host/rss?auth=ab+cd` therefore gets to the server as `ab cd`.
- **Why:** Private feeds that have `+` in their token or path cannot be subscribed or refreshed: the server fetches a different URL, and the user gets a 404 or a feed that is not valid.
- **Fix:** Set `percentEncodedQueryItems` with the value encoded by `.urlQueryAllowed` minus `+&=`, or replace `+` with `%2B` after you build the query.

## Await tables

**Sources/EarshotKit/Networking/HTTPClient.swift:URLSessionHTTPClient.send**
No stored state.

**Sources/EarshotKit/Networking/EpisodeDownloader.swift:URLSessionEpisodeDownloader.download**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `session.download(resumeFrom:)` / `session.download(from:)` (63, 65) | None. The struct has only `let` properties, and other calls write to other UUID-named staging files. | On a thrown `URLError`, nothing is written. On a non-2xx status, the temporary file stays where `URLSession` keeps it, and `URLSession` removes it. If `keep` throws after `moveItem` succeeds (the `resourceValues` read at 96), the file stays in `stagingDirectory` and nothing removes it later, because `DownloadFiles` has no sweep of the staging folder. This path is very rare. |

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.fetchFeed**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.addSubscription**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.removeSubscription**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.uploadPositions**
No stored state. (If a later chunk fails, the earlier chunks are already on the server. The caller sends the full batch again, and the server accepts that because positions are idempotent by `updatedAt`.)

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.send**
No stored state.

**Sources/EarshotKit/Networking/RetryPolicy.swift:RetryPolicy.run**
No stored state.
