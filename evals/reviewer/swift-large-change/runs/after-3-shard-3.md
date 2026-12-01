### URLSession cancellation is not reported as CancellationError
- **Where:** `Sources/EarshotKit/Networking/HTTPClient.swift:20`
- **Score:** 7 (Should-fix)
- **What:** `send` turns only the offline codes into `APIError.offline`. A cancelled task makes `session.data(for:)` throw `URLError(.cancelled)`, and `send` passes that error on as it is, not as `CancellationError`.
- **Why:** `refresh(_:)` in `LibraryController.swift` uses `if !(error is CancellationError) { recordRefreshFailure(podcastID, error) }` to skip cancellations. A cancelled pull to refresh, or a cancelled `refreshIfDue` when the view goes away, therefore counts as a failure on each feed it was reading. This adds 1 to `consecutiveFailures`, delays the next refresh through `RefreshSchedule`, and shows "Something went wrong." as the row subtitle.
- **Fix:**
```diff
         } catch let error as URLError where Self.offlineCodes.contains(error.code) {
             throw APIError.offline
+        } catch let error as URLError where error.code == .cancelled {
+            throw CancellationError()
         }
```

### Rejected resume data is sent again on every retry
- **Where:** `Sources/EarshotKit/Networking/EpisodeDownloader.swift:78`
- **Score:** 7 (Should-fix)
- **What:** `download` throws `DownloadError.resumeRejected` when the server does not accept the resume data. The only caller, `fail(_:token:error:)` in `LibraryController+Downloads.swift`, clears nothing for this error: it only writes `resumeData[episodeID]` for `.interrupted(let data?)`. Then `start(_:)` builds the next `DownloadRequest` with the same `resumeData[item.episodeID]`.
- **Why:** After the episode's file changes on the server, each retry sends the same stale resume data and gets 412/416 again. The episode cannot download until the user unsubscribes.
- **Fix:** Make `resumeRejected` mean "start again from the beginning": in `fail`, add `if case DownloadError.resumeRejected = error { resumeData[episodeID] = nil }`. Another option is for `download` to retry once with `session.download(from: request.url)` when it gets 412/416 with resume data.

### A plus sign in a feed URL changes on the wire
- **Where:** `Sources/EarshotKit/Networking/Endpoint.swift:40`
- **Score:** 6 (Should-fix)
- **What:** The feed URL goes into the query through `URLQueryItem` and `url.append(queryItems:)`, which does not percent-encode `+`. This assumes the server reads the query as a form, as most server frameworks do.
- **Why:** For a feed such as `https://example.com/rss?tag=a+b`, the server decodes `+` as a space and reads a different URL. The subscribe fails or follows the wrong feed, and the refreshes of that feed fail.
- **Fix:** Encode the value yourself: use `URLComponents.percentEncodedQueryItems` with a value encoded by a character set that leaves out `+`, `&` and `=` (`.urlQueryAllowed` minus `"+&="`).

### Failure branches leave the fetched file on disk
- **Where:** `Sources/EarshotKit/Networking/EpisodeDownloader.swift:78`
- **Score:** 4 (Should-fix)
- **What:** The async `session.download(from:)` and `session.download(resumeFrom:)` calls do not remove the file they return. The throws at lines 71, 78 and 80 do not remove `location`, and a failure of `resourceValues` at line 96 leaves `kept` in `stagingDirectory`.
- **Why:** Each failed download, such as a 404 error page or a 412 after a long transfer, leaves a file that nothing cleans up. Files left in the staging folder are not counted against the storage limit.
- **Fix:** After the `do` block, add `var fileToRemove: URL? = location` and `defer { if let fileToRemove { try? FileManager.default.removeItem(at: fileToRemove) } }`, and set it to nil after a successful `keep`. In `keep`, remove `kept` when `resourceValues` throws.

### A server timeout is reported as offline
- **Where:** `Sources/EarshotKit/Networking/HTTPClient.swift:34`
- **Score:** 4 (Should-fix)
- **What:** `offlineCodes` includes `.timedOut`, so a slow server or slow feed becomes `APIError.offline`.
- **Why:** The server reads slow feeds for the app (see the `LibraryClient` doc), so timeouts on a working connection are likely. The user then sees "You're offline. Try again when you're connected." and the feed row says "offline" when the device is online.
- **Fix:** Map `.timedOut` to its own case (or to `APIError.status(408)`), which `isTransient` still treats as transient, and show a "server is slow" message for it.

### Episode audio URL scheme is not checked
- **Where:** `Sources/EarshotKit/Networking/LibraryDTOs.swift:45`
- **Score:** 4 (Should-fix)
- **What:** `episode(podcastID:)` accepts any `audioUrl` from the server response, which comes from a third-party feed, and `download` gives it to `URLSession` without checking it. `file:`, `data:` and `http:` URLs are all accepted.
- **Why:** A feed author can point an enclosure at a `file:` URL. The download then copies a local file into the downloads folder as an episode, and `http:` enclosures fail only at download time under ATS.
- **Fix:** In `episode(podcastID:)`, return nil unless `audioUrl.scheme?.lowercased() == "https"`, or `"http"` if ATS exceptions are planned.

### Comment on keep is false for the async API
- **Where:** `Sources/EarshotKit/Networking/EpisodeDownloader.swift:85`
- **Score:** 3 (Nit)
- **What:** The comment says `URLSession` removes the file "when the call returns". The async `download` APIs do not remove it, and the caller must do so.
- **Why:** A reader trusts the comment and leaves out cleanup on the failure branches, as the finding above shows.
- **Fix:** Change it to "Moves the file to the staging folder. The async download APIs leave the file for the caller to move or remove."

## Await tables

**Sources/EarshotKit/Networking/EpisodeDownloader.swift:download**

| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `session.download(resumeFrom:)` / `session.download(from:)` (line 63/65) | None. The struct has only `let` fields, and each call stages its file under a new UUID name. | A URLSession error writes nothing. A non-2xx status (lines 71, 78, 80) leaves the temp file at `location`, and nothing removes it. A `resourceValues` failure (line 96) leaves `kept` in `stagingDirectory`, and nothing removes it. Both are reported above. |

**Sources/EarshotKit/Networking/HTTPClient.swift:URLSessionHTTPClient.send**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:fetchFeed**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:addSubscription**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:removeSubscription**
No stored state.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:uploadPositions**
No stored state on the device. If a later chunk fails, the server keeps the earlier chunks. The caller resends the whole batch, which is safe because the server keeps the newest `updatedAt`.

**Sources/EarshotKit/Networking/HTTPLibraryClient.swift:send**
No stored state.

**Sources/EarshotKit/Networking/RetryPolicy.swift:run**
No stored state.
