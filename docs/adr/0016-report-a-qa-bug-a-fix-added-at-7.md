# Report a QA bug that a fix added at score 7

Status: accepted. Amends ADR 0010 for the QA lane.

ADR 0010 made a re-review report an Added by a fix finding only at 8 or more, to stop Should-fix design and test gaps in the fixes' code from keeping fix runs going. On one large Swift change, a fix run added two QA bugs that each scored 7, a bug on a rare path. The re-review did not report them, and they came back only in later full reviews. A 7 in the QA lane is a bug by the score anchors, not a design or test gap. So in the QA lane, a re-review now reports an Added by a fix finding at 7 or more. The Architecture and Test lanes keep 8.

## Considered options

- **Keep 8 in every lane.** Rejected: a bug that a fix put there stays until someone starts a new full review, and nothing in the fix run's summary tells them to.
- **7 in every lane.** Rejected: Should-fix findings in the Architecture and Test lanes are the design and test gaps that ADR 0010 stopped.

## Consequences

- The reviewer brief's re-review section, the `Added by a fix, scored below 8` sort row of `rt-fix-findings` step 6, and the `Added by a fix` list of its summary use the gate of the finding's lane.
- The fix run's threshold still applies first: with `min=8`, a QA finding at 7 that a fix added is still Skipped.
- The cap of three fix runs still stops a chain of fixes.
