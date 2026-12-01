# Evals

Replays of `rt-code-review` work whose outcome is known, from past runs or from fixtures with seeded bugs, so a change to a brief can be checked against what really happens.

## Verifier replays

A replay feeds stored findings to fresh verifiers and compares their verdicts with the known outcome. It skips the reviewers, so reviewer randomness does not move the score.

Each case is a folder with three files:

| File | Holds |
|---|---|
| `target.md` | The target block the verifiers received, with the repo root replaced by `<worktree at <sha>>`. |
| `findings.md` | Every finding exactly as the reviewers returned it, with its finding ID. |
| `expected.md` | The verdict each finding should get, the range its score should fall in (such as 3 to 4), what settles it, and how to judge the run. |

To replay a case:

1. On a machine with the reviewed repo, run `git worktree add <path> <head sha>`, and put `<path>` in the target block's repo root.
2. In a session at that worktree, start one `rt-skills:rt-verifier` per finding in one message, with the prompt that step 3 of `skills/rt-code-review/SKILL.md` defines.
3. Run any host probes that the Unproven verdicts return, as step 3 defines.
4. Judge each verdict, and each Regraded score, against `expected.md`. A score outside its range means the anchors in `skills/rt-code-review/score.md` need work.

## Reviewer replays

A reviewer replay starts fresh reviewers of one lane on a fixed change with seeded bugs, and counts which bugs their findings catch. It checks a change to a lane's rule files or to `reviewer-brief.md`: record runs before the change and after it, then compare.

Each run samples: two runs over the same code can return different findings. So a case records three runs, and a bug is caught when at least 2 of the 3 catch it.

Each case is a folder in `evals/reviewer/`, written from scratch, because the fixture is public:

| File | Holds |
|---|---|
| `base/`, `head/` | The source tree before and after the reviewed change. |
| `make-repo.sh` | Builds the reviewed repo at the folder it is given, with one commit of `base/` and one of `head/`, and prints the base SHA. The SHAs are the same on every run. |
| `target.md` | The target block the reviewers receive, for the repo that `make-repo.sh` builds at the path it names. |
| `expected.md` | Each seeded bug: its ID, `file:line` at head, kind, the failure, its score range, and how to judge a run. Then a `Results` table, with one column per run. |
| `runs/` | Each run's return, verbatim, as `<label>-<n>.md`, such as `baseline-1.md` or `after-2.md`. |

To replay a case:

1. Delete the repo path that `target.md` names, if it exists. Run `make-repo.sh <that path>`. It leaves head checked out.
2. Check that the printed base SHA and `git rev-parse HEAD` match `target.md`. If they do not, the fixture changed: build the target block again, as `skills/rt-code-review/target.md` defines it in Ref mode, with BASE the base SHA.
3. In one message, start three `rt-skills:rt-reviewer` agents with no model override. Each prompt is the prompt that step 2 of `skills/rt-code-review/SKILL.md` defines for the lane: the target block; the role line, with `<skill>` the absolute path of `skills/rt-code-review` in your checkout and `<stack>` the target block's stack; then "Return findings in the shape the file defines, and nothing else.", with "findings and await tables" in place of "findings" for the QA lane. For the QA lane, the role line is "You are the QA reviewer. Read `<skill>/reviewer-brief.md`, `<skill>/score.md`, `<skill>/stacks/<stack>/stack.md`, `<skill>/rules/qa.md` and `<skill>/stacks/<stack>/qa.md`, then follow them." For another lane, put its name in place of `qa`.
4. Save each return verbatim in `runs/`.
5. Judge each run against `expected.md`, and fill in its column of the `Results` table: the finding ID and score for a caught bug, `—` for a miss, and the count of other findings.
6. When a run shows that a seeded bug is not a bug, or one of its findings names a real bug that was not seeded, fix the fixture and record every run again.

Cases built from employer code go in `evals/private/`, which git ignores: this repo is public.
