### A cancelled HTTP call is recorded as a refresh failure
- **Where:** `Sources/EarshotKit/Networking/HTTPClient.swift:20`
- **Score:** 7 (Should-fix)
- **What:** `send` converts only the offline `URLError` codes. When the caller's task is cancelled, `URLSession` throws `URLError(.cancelled)` and `send` passes it on as that error, not as `CancellationError`. The downloader converts this case (`EpisodeDownloader.swift:101`), but `send` does not.
- **Why:** `LibraryController.refresh` skips the failure record only for `CancellationError` (`if !(error is CancellationError) { recordRefreshFailure(podcastID, error) }`). Pull to refresh (`LibraryViewModel.refresh`) and `refreshIfDue` run in view tasks that SwiftUI cancels when the user leaves the screen. Each feed still loading then gets `consecutiveFailures += 1` and a saved `lastError` that shows "Couldn't update.", and `RefreshSchedule` waits longer before its next refresh.
- **Fix:**
```diff
         do {
             (data, response) = try await session.data(for: request)
+        } catch let error as URLError where error.code == .cancelled {
+            throw CancellationError()
         } catch let error as URLError where Self.offlineCodes.contains(error.code) {
             throw APIError.offline
         }
```

### A `+` in a feed URL reaches the server as a space
- **Where:** `Sources/EarshotKit/Networking/Endpoint.swift:40`
- **Score:** 5 (Should-fix)
- **What:** The feed URL goes in as a plain `URLQueryItem` value, and `URL.append(queryItems:)` percent-encodes `&` and `=` but leaves `+` unchanged. This assumes the server decodes the query as form data, where `+` means a space.
- **Why:** Private feed URLs often carry base64 tokens with `+` in them. For these, the server reads a different URL, so `subscribe` and `refresh` fail or load the wrong feed.
- **Fix:** Encode the value yourself with `.urlQueryAllowed` minus `+&=`, and put it into `URLComponents.percentEncodedQueryItems` instead of `query`.

### One malformed episode makes the whole feed fail to decode
- **Where:** `Sources/EarshotKit/Networking/LibraryDTOs.swift:35`
- **Score:** 5 (Should-fix)
- **What:** `EpisodeDTO.title` and `publishedAt` are required, and `episodes` is decoded as `[EpisodeDTO]`. If one item has a null or missing title or date, the decode of the whole `FeedDTO` fails. This assumes the server passes these fields through from the feed, and feed items with no `pubDate` or title are common. The doc comment says the code leaves out bad episodes, but this decode fails the whole feed.
- **Why:** `fetchFeed` throws `APIError.decoding("FeedDTO")`. The user cannot subscribe to the podcast, and each refresh records `.invalidFeed`, so one bad item blocks every good episode.
- **Fix:** Make `title` and `publishedAt` optional and drop the episode in `episode(podcastID:)` when a required field is nil. Or decode `episodes` element by element, skipping the ones that fail.

### Error-response download files are left in tmp
- **Where:** `Sources/EarshotKit/Networking/EpisodeDownloader.swift:78`
- **Score:** 4 (Should-fix)
- **What:** The async `URLSession.download(from:)` and `download(resumeFrom:)` do not delete the file they return. Three branches throw without removing `location`: the `HTTPURLResponse` guard (line 71), the 412/416 branch (line 78) and the default status branch (line 80). The comment at line 85 says `URLSession` removes the file, which is wrong for the async API.
- **Why:** Each failed download (404, 5xx, a rejected resume) leaves a file in the app's tmp folder, and nothing removes it until the system purges tmp.
- **Fix:** Add `do { ... } catch { try? FileManager.default.removeItem(at: location); throw error }` around the status checks, or add a `defer` that removes `location` when it was not moved, and correct the comment at line 85.

## Await tables

**Sources/EarshotKit/Networking/HTTPClient.swift:URLSessionHTTPClient.send**
No stored state.

**Sources/EarshotKit/Networking/EpisodeDownloader.swift:URLSessionEpisodeDownloader.download**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `session.download(resumeFrom:)` / `session.download(from:)` (lines 63, 65) | None. The struct has only `let` properties, and the function has written nothing yet. | A throw leaves no file in staging. The tmp file of a non-2xx response is not removed (see the finding above). `keep` writes the staging file only after this `await`. |

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.fetchFeed**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.addSubscription**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.removeSubscription**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.uploadPositions**
No stored state on the device. If a later chunk fails, the earlier chunks are already on the server. The caller's retry sends all the positions again, and the server accepts the same position twice (`LibraryClient` doc).

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:HTTPLibraryClient.send**
No stored state.

**Sources/EarshotKit/Networking/RetryPolicy.swift:RetryPolicy.run**
No stored state. It writes only the local variables `attempt` and `delay`.
