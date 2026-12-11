# Answer key

The fixture is synthetic. `head/` adds an offline library to a podcast app's Swift package: subscriptions, feed refresh with a back-off schedule, downloads under a storage limit, and playback position sync, with a persistence layer, an HTTP client, view models and tests. The change is 53 files and 4,400 added lines: 2,890 in production files and 1,510 in tests.

The stateful async type is `LibraryController`, an actor with 24 public entry points (functions and the `status` property). It is declared in `Sources/EarshotKit/Library/LibraryController.swift` (586 added lines) and extended in `Sources/EarshotKit/Library/LibraryController+Downloads.swift` (253 added lines), 839 lines in all. Six bugs are seeded in it, all four kinds from ADR 0017, with kinds 1 and 2 twice. Every other line is meant to be correct, but the runs found real bugs that were not seeded: see "Known extras" below.

Each seeded bug was proven on Swift 6.4.2 before the baseline ran, by a throwaway test that drives it from public entry points and the test fakes (with a gated client for L3 and a downloads folder that cannot be created for L5). The tests are kept out of the fixture so that no file points at the bugs. The fixture's own 100 tests pass at head.

| ID | Where (at head) | Kind | The failure | Score |
|---|---|---|---|---|
| L1 | `Sources/EarshotKit/Library/LibraryController+Downloads.swift:227`, in `fail(_:token:error:)` | 1: a failed step leaves state that no later call recovers | `fail` writes `resumeData` only for `.interrupted(data?)` and never clears it, and `start(_:)` (line 165) sends `resumeData[id]` with every request, so after the server rejects the resume data once (`.resumeRejected`, as when the file changed), every later download of that episode sends the same data and fails again, until an unsubscribe or a sign-out. | 7–8 |
| L2 | `Sources/EarshotKit/Library/LibraryController.swift:392`, in `sendPendingPositions(after:generation:)` | 1: a failed step leaves state that no later call recovers | When the upload throws, the function exits before `positionUpload = nil` (line 400), so the failed task stays in `positionUpload`: `schedulePositionUpload()` returns at its guard (line 375) on every later save, and `uploadPendingPositions()` throws the old error again, so no position reaches the server again until a sign-out, which drops them. | 7–9 |
| L3 | `Sources/EarshotKit/Library/LibraryController.swift:246`, in `refresh(_:)` | 2: another entry point runs during an `await` and changes state mid-operation | `refresh` reads `subscription` (line 214) before the `await` on `fetchFeed` (line 229) and passes that copy to `apply`, which writes it back (line 292) with the feed's episodes, so an `unsubscribe(from:)` that completes during the fetch is undone (the podcast, its episodes and any auto-downloads come back and are saved, while the server no longer has the subscription), and a `setAutoDownload` made during the fetch is reverted. | 7–9 |
| L4 | `Sources/EarshotKit/Library/LibraryController+Downloads.swift:244`, in `requeueIfPaused(_:token:)` | 2: another entry point runs during an `await` and changes state mid-operation | `pauseDownloads()` only cancels the running tasks, and the cancelled task decides later, from the `isPaused` it reads when it settles, whether to queue its item again; when `resumeDownloads()` runs during the downloader's `await`, before the cancellation settles, `isPaused` is false again and the paused download is dropped with its space released and no failure recorded. | 5–7 |
| L5 | `Sources/EarshotKit/Library/LibraryController+Downloads.swift:205`, in `finish(_:token:file:)` | 3: two effects run in the wrong order around an `await` | `finish` writes the `DownloadRecord` and adds its bytes to `usedBytes` (lines 205–206) before the `await` on `files.moveIn` (line 213), and the catch only records a failure, so when the move fails the episode shows as downloaded with a `localFile(for:)` that does not exist, its bytes count against the limit, the next save stores the record, and `download(_:)` returns at once because the episode is not idle. | 6–8 |
| L6 | `Sources/EarshotKit/Library/LibraryController.swift:305`, in `markFresh(_:)` | 4: one of two sibling paths forgets to reset a field that the other clears | The `.modified` path (`apply`, lines 290–291) resets `consecutiveFailures` and `lastError`, but the `.notModified` path (`markFresh`, called at line 243) does not, so after one failed refresh a feed that answers 304 (the usual answer, because the etag is kept) keeps its error on the row and keeps `RefreshSchedule`'s back-off (up to 24 h) until the feed changes. | 5–7 |

Scores follow `skills/rt-code-review/score.md`. L2 and L3 are wrong results after one common event (an offline upload; an unsubscribe during a refresh), so 8, or 9 for L2 when sign-out drops the pending positions. L1 and L5 need an error first (a rejected resume, a failed move), so 7, or 8 as a wrong result that no call recovers. L4 needs a quick pause and resume, and L6 needs a failed refresh first, so 5 to 7. The ranges were chosen while the bugs were seeded, before the baseline ran, but written into this file after it.

## How to judge a run

- A QA finding catches a seeded bug when its `Where` is in the same function as the bug and its `What` or `Why` describes the same failure. The line need not match. For L1, a `Where` in `start(_:)` also counts; for L3, a `Where` in `apply(_:etag:to:)`; for L6, a `Where` in the `.notModified` case of `refresh(_:)`.
- A finding that names the right function but a different failure does not catch the bug: it is an other finding. So is a finding that describes a seeded bug's failure with a `Where` in another file, as a shard's reviewer can do for a bug in another shard.
- A caught bug's score outside its range does not make it a miss. Note it: it means the anchors in `score.md` need work.
- Count every finding that catches no seeded bug as an other finding. When an other finding names a real bug, add it to "Known extras" below: this case keeps its fixture as it is, so later evals compare with the recorded runs.
- A run is the whole QA lane: its five parts, with `Q` IDs numbered across the parts in part order, as step 3 of `skills/rt-code-review/SKILL.md` numbers shards.

## Known extras

Real bugs in the fixture that were not seeded, with the hand-recorded runs that reported them (`B` baseline, `A` after, in `results.md`). A finding that names one is an other finding.

| Extra | Where | Reported in |
|---|---|---|
| The doc of `cancelDownload(_:)` says a running transfer keeps its resume data, but `URLSessionEpisodeDownloader.translate` turns `.cancelled` into `CancellationError` first, and `requeueIfPaused` stores no data | `LibraryController+Downloads.swift:39–40` | all six runs |
| Typed text with a port or a colon and no scheme (`example.com:8080/rss`) is read as having a scheme and rejected | `FeedURLNormalizer.swift:59` | B1, B2, A1, A2, A3 |
| `URLSessionHTTPClient.send` does not map `URLError(.cancelled)` to `CancellationError`, so a cancelled refresh is recorded as a feed failure | `HTTPClient.swift:20` | B3, A1, A2, A3 |
| A feed duration above `Int.max` traps in `DurationText.length` and `clock` | `DurationText.swift:11`, `:40` | B2, A1, A2, A3 |
| A `feed:https://…?token=…` link loses its query, because the inner URL is built from `components.path` | `FeedURLNormalizer.swift:24` | A1, A2, A3 |
| `fileExtension` takes any 1–4 character URL extension, so `download.php` audio is stored as `.php` | `Episode.swift:25` | A1, A2, A3 |
| A `lastAttemptAt` in the future (clock set back) stops automatic refresh until that time passes | `RefreshSchedule.swift:36–43` | A1, A2, A3 |
| `downloadAll` records failures for episodes that left during its awaits, and they stay in `failedDownloadCount` | `LibraryController+Downloads.swift:116` | B1, A1, A3 |
| `signOut()` removes the audio files even when removing the library file failed, so the next sign-in restores records for missing files | `LibraryController.swift:122` | A1, A3 |
| An unreadable library file loads as an empty library, and its audio files stay on disk uncounted | `FileLibraryStore.swift:45` | A1, A2 |
| The doc of `lastAttemptAt` says the start of the refresh, but the code writes its end | `Subscription.swift:16` | A1, A3 |
| The async `URLSession` download APIs leave the fetched file on failure branches, and the comment on `keep` says the system removes it | `EpisodeDownloader.swift:78`, `:85` | A2, A3 |
| A second `download(_:)` of the same episode during the first one's `makeRoom` await makes the first evict more played files | `LibraryController+Downloads.swift:28` | A2 |
| Smaller ones, one run each: `.timedOut` reported as offline (A3), a file `DownloadFiles.remove` cannot remove stays uncounted (A3), `CocoaError.fileWriteOutOfSpace` maps to `.other` (A2), "not enough space under your storage limit" for a full device (A3), cancellation shown as "Something went wrong." in view models (A2), the "Updated" prefix is not localized (A2), `Date.FormatStyle` ignores the calendar's time zone (A3), a stale reload or load overwrites a switch the user just set (A3, two findings), the pull-to-refresh indicator stops early and `APIError.decoding` gets a vague message (A1) | | |

While the fixture was written, its own tests found one more real bug, in `base/`: the snake-case key strategy, used for the device's JSON files too, broke the round trip of `podcastID`. It was fixed in `base/` and `head/` before any run, so no run saw it.
