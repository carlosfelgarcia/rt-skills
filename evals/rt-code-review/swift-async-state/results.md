# Results

| Date | Variant | Base | Model | Runs | Baseline grade | Variant grade | Conclusion | Notes |
|---|---|---|---|---|---|---|---|---|

## Before rt-eval

The runs below were recorded by hand, before `rt-eval`, as `Agent` subagents of a session rather than isolated headless runs. Their returns are in `runs/`.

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
