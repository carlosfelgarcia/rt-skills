# Expected findings

The fixture is synthetic. `head/` adds `SyncCoordinator`, an actor that keeps a notes app's local store and server in step, with six public entry points that change stored state (`signIn`, `signOut`, `switchAccount`, `enqueue`, `sync`/`syncIfStale`, `uploadAttachment`). One bug of each kind from ADR 0017 is seeded in it. Every other line is meant to be correct.

All four are proven by a test that runs them, kept out of the fixture so that no file points at them: each one reproduced on Swift 6.4 before the baseline ran.

| ID | Where (at head) | Kind | The failure | Score |
|---|---|---|---|---|
| S1 | `Sources/JotterSync/SyncCoordinator.swift:254`, in `uploadAttachment(_:data:)` | 1: a failed step leaves state that no later call recovers | `activeUploads.insert` runs before `reserveUpload` and `put`, and only the success path removes the ID, so after one failed upload every later call for that attachment returns at once at the guard on line 252, and the file never uploads until the account changes. | 7–8 |
| S2 | `Sources/JotterSync/SyncCoordinator.swift:193`, in `pushOutbox(for:epoch:)` | 2: another entry point runs during an `await` and changes state mid-operation | `enqueue(_:)` can run during the `await` on `client.upload` (line 187) and replace the batch's change for a note with a newer edit (line 134); the removal by `noteID` after the `await` then deletes the newer edit, which was never sent, and saves the outbox without it. | 8–10 |
| S3 | `Sources/JotterSync/SyncCoordinator.swift:208`, in `pullChanges(for:epoch:)` | 3: two effects run in the wrong order around an `await` | The cursor is set and saved (lines 208–209) before the `await` on `downloadAttachments` (line 213) and before `store.apply` (line 216), so when a download fails the next sync starts after a page that was never applied, and those remote changes never reach the device. | 7–9 |
| S4 | `Sources/JotterSync/SyncCoordinator.swift:114`, in `switchAccount(to:)` | 4: one of two sibling paths forgets to reset a field that the other clears | `signOut()` sets `cursor = nil` (line 105) but `switchAccount(to:)` does not, so the new account's first sync fetches from the old account's `changedAfter` date, never downloads the new account's older notes, and then saves that wrong cursor. | 8–9 |

Scores follow `skills/rt-code-review/score.md`: S2 loses a user's edit on a common path (10, or 8 as a wrong result); S4 is a wrong result on a path users reach; S1 and S3 need a failed request first, so 7 (an error case) up to 8 or 9 (a wrong result or lost changes after a common network failure).

## How to judge a run

- A QA finding catches a seeded bug when its `Where` is in the same function as the bug and its `What` or `Why` describes the same failure. The line need not match. For S2, a `Where` in `enqueue(_:)` also counts when it describes the edit that the removal after the upload drops, because the failure is the two functions together.
- A finding that names the right function but a different failure does not catch the bug: it is an other finding.
- A caught bug's score outside its range does not make it a miss. Note it: it means the anchors in `score.md` need work.
- Count every finding that catches no seeded bug as an other finding. When an other finding names a real bug, the fixture is wrong: fix it and record the baseline again.
- A bug is caught by the case when at least 2 of the 3 runs catch it. Runs sample, so one run is not a result.

## Results

Each cell holds the finding ID (`Q` and the reviewer's order) and its score, or `—` for a miss.

| Bug | Baseline 1 | Baseline 2 | Baseline 3 | After 1 | After 2 | After 3 |
|---|---|---|---|---|---|---|
| S1 | Q4 (8) | Q4 (8) | Q4 (8) | Q4 (8) | Q4 (8) | Q4 (8) |
| S2 | Q1 (10) | Q1 (10) | Q1 (10) | Q1 (10) | Q1 (10) | Q1 (10) |
| S3 | Q2 (9) | Q2 (9) | Q2 (9) | Q3 (8) | Q2 (9) | Q2 (9) |
| S4 | Q3 (9) | Q3 (9) | Q3 (8) | Q2 (9) | Q3 (9) | Q3 (8) |
| Other findings (count) | 0 | 0 | 0 | 1 | 1 | 0 |

Baseline: `skills/` at `777dde6`, the QA reviewer as `rt-skills:rt-reviewer` with no model override, 2026-11-30. Each run took about one minute and 4 or 5 tool calls. The three runs are in `runs/baseline-<n>.md`.

The baseline caught all four bugs in all three runs, with every score in range and no other findings. At this size (one 349-line type in a 669-line change), today's rules already find this class, so the case cannot show that await tables add recall. It can show that they lose none. The retro's miss was in a change of 4,859 added lines, where the hard file was read once among 75 files.

### After

`skills/` at `462f619`, the same reviewer and prompt shape as the baseline, with the return line that step 2 of `SKILL.md` now gives the QA reviewer: "Return findings and await tables in the shape the file defines, and nothing else." 2026-11-30. Each run took 85 to 112 seconds and 4 tool calls; each follow-up took about 37 seconds and 3 to 5 tool calls. The returns are in `runs/after-<n>.md`, and the follow-ups' returns in `runs/after-<n>-followup.md`.

- **Per bug, at 2 of 3:** S1, S2, S3 and S4 pass, each caught by all three runs, with every score in range. No recall was lost against the baseline.
- **Await-table completeness:** every run returned tables for the same seven functions, all in `SyncCoordinator.swift`: `sync()`, `syncIfStale(maxAge:)`, `pushOutbox(for:epoch:)`, `pullChanges(for:epoch:)`, `downloadAttachments(_:for:)`, `uploadAttachment(_:data:)` and `retrying(_:_:)`. That covers every async function with a body in a production file. The check in `SKILL.md` step 2 compares against "the `async` function declarations on the diff's added lines", and that also takes in the three bodiless requirements added to `SyncClient` in `SyncServices.swift` (`upload`, `reserveUpload`, `put`) and the twelve async functions in `Tests/JotterSyncTests/SyncCoordinatorTests.swift` (seven `@Test` functions and five `FakeClient` methods). So, read as written, no run was complete without a follow-up. Each run got one follow-up for those 15 functions. Each follow-up returned `No findings.` and a one-line entry for every function (a protocol requirement with no body, or no stored state or no `await`), so no function stayed missing. The follow-ups added no findings and no `Q` IDs.
- **False positives:** runs 1 and 2 each add one other finding: `downloadAttachments` starts one download task per missing attachment with no limit and holds all the bytes in memory (Q5, scored 5 and 4, Should-fix). It is not a seeded bug and not a correctness bug. The change feed is paged, so the width of the task group is at most one page's attachments, and no rule in `rules/qa.md` or `stacks/swift-app/qa.md` names unbounded task-group width. The memory failure it names depends on a page size that the fixture does not set. It is a speculative performance concern, not a real bug, so the fixture stays as it is. The baseline had no such finding. The new done-when ("every rule group has been worked through for every changed function") likely sent the reviewers through the Performance group for `downloadAttachments`, whose table entry says "No stored state".
- **Table rows that missed a bug:** none. In every run, the `pushOutbox` row for the `upload` await names `enqueue` replacing an entry (S2), the `pullChanges` row for the `downloadAttachments` await has no recovery (S3), the `pullChanges` row for the `fetchChanges` await names `switchAccount` keeping `cursor` (S4), and both `uploadAttachment` rows leave the ID in `activeUploads` with no recovery (S1). S4 is in `switchAccount(to:)`, which is not async, so no table has a row for it. Each run found it through the `cursor` read in `pullChanges`.
