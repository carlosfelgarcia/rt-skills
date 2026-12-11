# Results

| Date | Variant | Base | Model | Runs | Baseline grade | Variant grade | Conclusion | Notes |
|---|---|---|---|---|---|---|---|---|

## Before rt-eval

The runs below were recorded by hand, before `rt-eval`, as `Agent` subagents of a session rather than isolated headless runs. Their returns are in `runs/`.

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

**Wall time, tool calls and tokens.** The baseline's three reviewers ran at once and took 284, 213 and 227 s, with 13, 10 and 12 tool calls and 105k, 88k and 90k tokens. Each after-run's five shard reviewers ran at once: After 1 took 237 s of wall time (shards 112–237 s), 43 tool calls and 328k tokens; After 2 took 230 s (111–230 s), 41 tool calls and 342k tokens; After 3 took 222 s (93–222 s), 38 tool calls and 335k tokens. An after-run costs about 3.6 times the baseline's tokens and the same wall time.

**Rules found ambiguous.**

- `SKILL.md` step 2, QA shards: "split the production files into **QA shards** of about the shard size". It does not say how to cut. After the 839-line type, 2,051 lines were left: three shards of about 684 or four of about 513 are both "about" 600, and a greedy cut in path order gives 598, 603, 580 and 270. This case used four shards along folder lines, the same in all three runs.
- `SKILL.md` step 2, Await tables: "the `async` functions that have a body and are declared on the diff's added lines in production files", against `reviewer-brief.md`: "names every async function with a body that the change adds or changes". `URLSessionHTTPClient.send` is changed (its body has new lines) but its declaration line is not added, so the reviewers name it and the main session's check does not ask for it. Neither file says which one wins.
- `reviewer-brief.md`: "a `**<file>:<function>**` line for each function its done-when names". It does not say what a reviewer whose scope has no async function returns. Shard 2 returned a sentence in each run. The brief also does not say whether a `Task { }` body, such as the observation loop of a view model's `start()`, is a function: two runs gave it an entry.
- The shard line: "Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it." When the cause is in another shard's files, there is no changed line in the reviewer's files that causes it, and the line does not say to drop the finding. Three times a reviewer kept it and anchored it at a line in its own files (After 2 Q21 and Q22, After 3 Q13), so the seeded bug came back as a duplicate in another shard.
- `stacks/swift-app/qa.md`: "fill one row per `await`" with the given header. One reviewer (After 2, shard 5) shortened the column headers to "Entry points while suspended, and what each reads" and "Each failure branch". The rule says what the table holds but not that the header is fixed.
