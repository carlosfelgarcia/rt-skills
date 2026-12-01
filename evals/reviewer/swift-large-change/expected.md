# Expected findings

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
- Count every finding that catches no seeded bug as an other finding. When an other finding names a real bug, list it under "Known extras" below. This case does not fix the fixture and record the baseline again, as `evals/README.md` says, because the brief that made it asked to list such bugs instead.
- A bug is caught by the case when at least 2 of the 3 runs catch it. Runs sample, so one run is not a result.
- An after-run is one run of the whole QA lane: its shards and any follow-up, with `Q` IDs numbered across them as step 3 of the new `SKILL.md` says.

## Results

Each cell holds the finding ID (`Q` and the order across the run's reviewers) and its score, or `—` for a miss.

| Bug | Baseline 1 | Baseline 2 | Baseline 3 | After 1 | After 2 | After 3 |
|---|---|---|---|---|---|---|
| L1 | Q6 (7) | Q4 (7) | Q6 (7) | Q6 (7) | Q7 (7) | Q5 (7) |
| L2 | Q1 (8) | Q1 (8) | Q2 (8) | Q1 (8) | Q2 (8) | Q2 (8) |
| L3 | Q2 (8) | Q2 (8) | Q1 (8) | Q2 (8) | Q1 (8) | Q1 (8) |
| L4 | Q3 (8) | Q5 (7) | Q5 (7) | Q5 (7) | Q4 (8) | Q4 (7) |
| L5 | Q5 (7) | Q3 (7) | Q4 (7) | Q4 (7) | Q6 (7) | Q3 (7) |
| L6 | — | — | Q3 (8) | Q3 (8) | Q3 (8) | — |
| Other findings (count) | 4 | 3 | 2 | 18 | 17 | 22 |

Baseline: `skills/` at `777dde6` (this branch), the QA reviewer as `rt-skills:rt-reviewer` with no model override, the prompt of step 2 of that `SKILL.md`, 2026-11-30. The three runs ran at once. The returns are in `runs/baseline-<n>.md`.

After: `skills/` at `3c551ee` on `feat/qa-shards-await-tables` (its `skills/` is the same as at `ca0b579`), with this session as the main session of step 2 of its `SKILL.md`, for the QA lane only, 2026-11-30. Each run started its five shard reviewers in one message. The returns are in `runs/after-<n>-shard-<k>.md`. No run needed a follow-up, so there is no `-followup.md`.

### Outcome

**Per bug, at 2 of 3.**

| Bug | Baseline | After |
|---|---|---|
| L1 | pass (3 of 3) | pass (3 of 3) |
| L2 | pass (3 of 3) | pass (3 of 3) |
| L3 | pass (3 of 3) | pass (3 of 3) |
| L4 | pass (3 of 3) | pass (3 of 3) |
| L5 | pass (3 of 3) | pass (3 of 3) |
| L6 | fail (1 of 3) | pass (2 of 3) |

The new rules lost no seeded bug and gained L6 at the pass line, by one run (1 of 3 to 2 of 3). That is the smallest change the 2-of-3 rule can show, so it is a weak signal. L6 is the only bug whose code is not around an `await`: `markFresh` is synchronous, and the await table's last column asks where a failure leaves each field, not whether a later success clears it. Each run that found it found it as a finding of shard 1, and in After 2 the view-model shard also described it from `LibraryViewModel.subtitle(for:)`. The baseline did not show the miss from issue #15: one reviewer reading 4,400 lines still found L1 to L5 in every run. At this size the hard type still stands out by name and size, and no baseline run skipped it.

Scores outside the range: L4 was scored 8 in Baseline 1 and After 2 (range 5–7), and L6 was scored 8 in each of its three catches (range 5–7). Both reviewers read "a quick pause and resume" and "a 304 after one failure" as a path users reach (8), not a rare path (7). The anchors in `score.md` do not say which one a path is when it needs a common event in a narrow window.

**Shard list (the same in all three after-runs).** 2,890 added production lines, above 600, so the production files were split into five shards. `LibraryController` (839 lines over two files, found with `git grep -nE "(class|struct|actor|enum|protocol) LibraryController\b|extension LibraryController\b" HEAD`) is above the shard size, so it got a shard to itself. The other extensions in production files (`LibraryError`, `Podcast`, `Endpoint`, `Array`) are in the same file as their type, or of a type the change does not declare. The other 2,051 lines were cut into four shards of 459 to 582 lines along the folders:

1. `Library/LibraryController.swift`, `Library/LibraryController+Downloads.swift` (839)
2. `Library/DownloadQueue.swift`, `Library/EvictionPlanner.swift`, `Library/RefreshSchedule.swift` and the nine `Models/` files (582)
3. the eight `Networking/` files (502)
4. the three `Persistence/` files, the four `Utilities/` files and `ViewModels/DownloadsViewModel.swift` (508)
5. `ViewModels/LibraryViewModel.swift`, `PlaybackProgressRecorder.swift`, `PodcastDetailViewModel.swift`, `StorageSettingsViewModel.swift`, `UserMessage.swift` (459)

**Await-table completeness.** The check covered 45 functions: the `async` functions with a body declared on added lines of production files (14 in shard 1, none in shard 2, 7 in shard 3, 6 in shard 4, 18 in shard 5). Five more `async` declarations on added lines are protocol requirements (`LibraryClient`, `EpisodeDownloader`) and were left out, as the rule says. In every run, every one of the 45 had a `**file:function**` entry, so no function was missing and no follow-up ran. The reviewers also added entries the check does not ask for: `URLSessionHTTPClient.send` (shard 3, all runs; its body changed but its declaration line did not) and the observation `Task` bodies of `start()` (shard 5 in After 2, shard 4 in After 3). Shard 2 had no async functions and returned a sentence that said so, in place of entries.

Table rows that missed a bug: in After 3, shard 1's `refresh(_:)` row for the `fetchFeed` await says the failure branch is recorded and "the next `refreshAll` tries again", with nothing on what a later 304 leaves in `consecutiveFailures` and `lastError`. That run missed L6. Every other seeded bug is named in a row of each run's shard-1 tables: L1 and L4 in the `runDownload` row, L2 in the `sendPendingPositions` and `uploadPendingPositions` rows, L3 in the `refresh` and `unsubscribe` rows, and L5 in the `finish` row.

**Other findings.** The after-runs return about six times the baseline's other findings (18, 17 and 22 against 4, 3 and 2), mostly from shards 2 to 5, the files outside the hard type (shard 1 returned 3, 2 and 3 of them). They fall into three groups:

- Restatements of a seeded bug from another shard, with a `Where` in the reviewer's own files: After 2 Q21 (L6, at `LibraryViewModel.swift:108`) and Q22 (L2, at `PlaybackProgressRecorder.swift:61`); After 3 Q13 (L1, at `EpisodeDownloader.swift:78`). They count as other findings by the rule above.
- False positives: findings that rest on behavior the fixture does not define, and that the reviewer itself labels as an assumption. Baseline 1 Q8 (each position save rewrites the library file: a cost, not a defect). After 1 Q14, Q15 (an empty `audio_url` or `artwork_url` string from the server), Q16 (`+` in a feed URL, if the server form-decodes), Q22 (a NaN time from the player). After 2 Q13 (`+`), Q14 (an episode with no title or date). After 3 Q14 (`+`), Q17 (a `file:` enclosure URL).
- Real bugs that were not seeded, listed below.

**Known extras.** Real bugs in the fixture that were not seeded, with the runs that reported them. The fixture is left as it is, so later replays compare with these runs.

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

**Wall time, tool calls and tokens.** The baseline's three reviewers ran at once and took 284, 213 and 227 s, with 13, 10 and 12 tool calls and 105k, 88k and 90k tokens. Each after-run's five shard reviewers ran at once: After 1 took 237 s of wall time (shards 112–237 s), 43 tool calls and 328k tokens; After 2 took 230 s (111–230 s), 41 tool calls and 342k tokens; After 3 took 222 s (93–222 s), 38 tool calls and 335k tokens. An after-run costs about 3.6 times the baseline's tokens and the same wall time.

**Rules found ambiguous.**

- `SKILL.md` step 2, QA shards: "split the production files into **QA shards** of about the shard size". It does not say how to cut. After the 839-line type, 2,051 lines were left: three shards of about 684 or four of about 513 are both "about" 600, and a greedy cut in path order gives 598, 603, 580 and 270. This case used four shards along folder lines, the same in all three runs.
- `SKILL.md` step 2, Await tables: "the `async` functions that have a body and are declared on the diff's added lines in production files", against `reviewer-brief.md`: "names every async function with a body that the change adds or changes". `URLSessionHTTPClient.send` is changed (its body has new lines) but its declaration line is not added, so the reviewers name it and the main session's check does not ask for it. Neither file says which one wins.
- `reviewer-brief.md`: "a `**<file>:<function>**` line for each function its done-when names". It does not say what a reviewer whose scope has no async function returns. Shard 2 returned a sentence in each run. The brief also does not say whether a `Task { }` body, such as the observation loop of a view model's `start()`, is a function: two runs gave it an entry.
- The shard line: "Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it." When the cause is in another shard's files, there is no changed line in the reviewer's files that causes it, and the line does not say to drop the finding. Three times a reviewer kept it and anchored it at a line in its own files (After 2 Q21 and Q22, After 3 Q13), so the seeded bug came back as a duplicate in another shard.
- `stacks/swift-app/qa.md`: "fill one row per `await`" with the given header. One reviewer (After 2, shard 5) shortened the column headers to "Entry points while suspended, and what each reads" and "Each failure branch". The rule says what the table holds but not that the header is fixed.
