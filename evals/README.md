# Evals

Cases whose outcome is known, from fixtures with seeded bugs or from past runs, so a change to a skill, brief or rule can be measured against what really happens. Run them with `/rt-skills:rt-eval <subject path>`: it finds every case whose `Covers` line names the subject, runs the subject at a base ref and as it is now on each case, grades both, and records a row in each case's `results.md`.

Each case is a folder in `evals/<group>/`, in the format of [`skills/rt-eval/case-format.md`](../skills/rt-eval/case-format.md).

| Case | Entry | Shows |
|---|---|---|
| [`rt-code-review/swift-async-state`](rt-code-review/swift-async-state/) | Caller: the QA reviewer | one async state bug of each kind from ADR 0017 in a 669-line change |
| [`rt-code-review/swift-large-change`](rt-code-review/swift-large-change/) | Caller: the QA lane, five shards | six async state bugs in one actor, among 53 files and 4,400 lines |
| [`rt-code-review/swift-simplicity`](rt-code-review/swift-simplicity/) | Caller: the Simplicity reviewer | six kinds of needless complexity in a 434-line change, and four traps that look like them |

A verifier replay is a Caller case too: its prompt is the verifier's prompt from step 3 of `skills/rt-code-review/SKILL.md` with one stored finding, its Agent `agents/rt-verifier.md`, and its answer key the verdict and score range that finding should get.

Each fixture is written from scratch, because this repo is public. Cases built from employer code go in `evals/private/`, which git ignores.
