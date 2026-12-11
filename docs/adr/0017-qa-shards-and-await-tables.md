# Split a large change across QA reviewers, and make them return await tables

Status: accepted.

On one large Swift change (75 files, 4,859 added lines), one QA reviewer read the whole change. It read the diff of the change's one stateful async type (606 added lines) once, and returned three findings, none in that type. Later reviews found eight bugs in the code it had read, and seven of them were in that type. All seven were one class: a multi-step async operation over stored state, where a failed step leaves state that no later call recovers, another entry point runs during an `await`, two effects run in the wrong order around an `await`, or one of two sibling paths forgets a field. The QA rules had one bullet on partial state and one on reentrancy, and the reviewer's done-when ("every changed file has been checked against every rule") was something nobody could check.

So we made two changes, both in the QA lane only:

- **QA shards.** When a first review's change has more than 600 added production lines, the main session splits the production files into **QA shards** of about 600 lines, with all the files of one type kept together, and starts one QA reviewer per shard. Each one gets the full target block, so it can read every caller, but it reports only findings whose `Where` is in its own files. `Q` IDs number on across shards.
- **Await tables.** For each changed async function that writes stored state, the QA reviewer returns an **await table**: one row per `await`, naming which entry points can run while the function is suspended and what each reads, and where each failure branch leaves each field and which later call recovers it. It lists every changed async function, with a one-word row for those that write no stored state. The main session compares that list with the `async func` declarations in the diff, starts one more QA reviewer for any it is missing, and names any still missing in its reply.

## Considered options

- **Rely on a panel (ADR 0015).** Rejected as the only answer: a second model gives a second view of the change, not a deeper read of its hardest file, and one panelist is still one reviewer reading 4,859 lines.
- **Run the review more times.** Rejected: two full runs over the same code returned 3 and 5 QA findings with no overlap. More samples cost a full review each, and none of them has to trace the hard file.
- **Shard every lane.** Rejected: the Architecture reviewer needs the whole change to judge boundaries, and the evidence is only about QA.
- **Put the await tables in the report.** Rejected: they check the reviewer's work, and they are not a result for the user. Putting them in the report would also change `render.py`.

## Consequences

- A large change starts more agents: more QA reviewers, and in a panel, twice as many. Verifiers start in waves of at most 20 so they stay under the host's agent limit, and a verifier refused at the start is retried once.
- 600 lines is a starting point to tune.
- A shard cannot report outside its own files. An issue that crosses shards, such as a broken caller, is reported at the changed line in the shard's own files that causes it.
- A re-review never shards and returns no await tables, because its diff is one fix run (ADR 0010).
- In a panel, each panelist's tables are checked on their own. A follow-up reviewer runs on the panelist that missed the functions, and its findings count as that panelist's.
- The await tables go in `qa-tables.md` in the run folder, not in the report or the findings file. `rt-fix-findings` never reads them.
- The pipeline stack gets the trace of failure branches over stored state through `rules/qa.md`, but no await table, because its code does not use `await`.
- `evals/rt-code-review/swift-async-state/` holds a synthetic fixture with the four bug kinds seeded in it. It records a baseline of three QA reviewer runs from before the change, and three runs from after it.
