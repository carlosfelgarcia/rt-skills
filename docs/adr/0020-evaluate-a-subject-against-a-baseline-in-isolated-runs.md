# Evaluate a subject against a baseline, in isolated runs

Status: accepted.

`rt-eval` judges a **subject**, the instruction text an agent reads, by how an agent does its job with it, not by reading it. It takes its method from poteto's eval playbook (`pstack/skills/poteto-mode/playbooks/eval.md`): plan the cases, keep the runs blind to the eval, run them, and grade them with a judge that sees only labels. Three of its choices depart from the obvious path, and only make sense together.

**Always comparative.** An eval has two arms, the **baseline** (the subject at a base ref, or no subject at all) and the **variant** (the subject in the working tree), on the same cases. A grade on its own means nothing: a judge's scale drifts from one pass to the next, so a lone 7 cannot be set against anything. Both arms get a **grade** in the same pass on one scale, so the variant's grade says how good it is, and the gap says whether the change helped.

**Runs are isolated headless sessions.** Each run is a `claude -p` session in a fresh folder outside the repo, with a name a real project might have, started with `--setting-sources project` and `--plugin-dir` at a copy of the arm's subject. It loads none of the user's plugins, global CLAUDE.md, hooks or memory, so the installed version of the subject does not sit beside the arm's copy, and the user's own rules do not steer both arms. It finds and loads a skill as it would for a user, so an eval also shows when a subject does not trigger, and its `stream-json` transcript shows which files it really read.

**A Claude judge by default.** The playbook puts the judge on a different model family, because its candidates are different models and a judge favours its own family's output. Here both arms run on one model, so that bias falls on both arms alike and cancels in the comparison. A judge of another family runs only when the user names one with `judge=`, since most setups have no second family at hand.

## Considered options

- **Grade one subject on its own.** Rejected: the grade drifts between passes, and the question a user asks of a change is whether it helped.
- **Runs as `Agent` subagents.** Rejected: a subagent inherits the session's plugins and settings, and it uses a skill only when its prompt points at it, which tells it what is being measured.
- **Spread the runs across model families.** Rejected: that measures the models, not the subject. Both arms run on the model the subject is written for, Opus unless `model=` names another.
- **Require a judge of another family, as the panel does (ADR 0015).** Rejected: it would stop most rubric cases, and with one model across both arms it buys little.

## Consequences

- A run edits files and runs builds without prompts (`--permission-mode bypassPermissions`), so the main session compares the subject repo's `git status --porcelain` and HEAD before and after each wave, and stops when either changed.
- A case that needs part of the user's setup plants it in the fixture.
- Everything a run sees, but not the subject or the fixture's own source, is checked against the playbook's banned words (`eval`, `test`, `judge`, `rubric`, `score` and the rest, plus `baseline` and `variant`) before any run starts.
- The reviewer replays in `evals/` move into rt-eval's case format, and `rt-eval` replaces their manual procedures.
- When one arm lacks the slash command that a case starts with, the arms get different prompts: the command, and the same request in plain words. The command alone would leave that arm with nothing to do, and a request in plain words can't start a skill that only a user may start. How well the plain words match the command then bears on the result, so the user approves both.
