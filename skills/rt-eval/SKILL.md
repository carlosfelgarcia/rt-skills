---
name: rt-eval
description: Eval a skill, rule, brief, CLAUDE.md or prompt by running agents with and without the change on the same cases, in isolated headless sessions. Grades both and says whether the change is Good, Needs more work or Inconclusive.
disable-model-invocation: true
argument-hint: "<subject path>... [base=<ref> | base=none] [runs=<N>] [model=<model>] [judge=<model | provider/model>] [timeout=<minutes>]"
---

# RT eval

An **eval** compares two arms on the same **cases**: the **baseline**, the **subject** at a base ref or no subject at all, and the **variant**, the subject as it is in the working tree. Each arm does each case several times, and each of those **runs** is an isolated headless `claude` session that sees only its arm's copy of the subject and the case's project (ADR 0020). Each arm gets a **grade** from 1 to 10, and the eval ends in a **conclusion**: Good, Needs more work or Inconclusive.

The eval is **blind**. A run sees an ordinary task in an ordinary project, with no word that it is measured, and the judge sees each run by a label, never by its arm.

`<skill>` below is this skill's base directory, `<runner>` is `python3 <skill>/runner.py`, and the **subject's repo** is the git repo that holds the subject.

## 1. Resolve the subject

The first argument is the subject's path, or the paths of several skill folders when they only work together: they are then one subject, all of them in the variant and none in the baseline. After the paths, in any order: `base=<ref>` or `base=none`, `runs=<N>` (default 3), `model=<model>` (default `opus`), `judge=<model>` or `judge=<provider>/<model>` (default: a Claude judge on `opus`), and `timeout=<minutes>` (default 20). Stop with one sentence when a path is missing, another argument is none of these, or `claude` is not on the PATH.

Several skills always have `base=none`. For one subject with no `base`, the base is `git merge-base <default> HEAD` in the subject's repo, `<default>` being `git symbolic-ref --short refs/remotes/origin/HEAD` without its `origin/`, or `main` when that fails.

Make the run folder `/tmp/rt-eval/runs/<subject name>-<YYYYmmdd-HHMMSS>/`, named after the first skill when there are several, and run `<runner> arms <subject>... <base> <run folder>`. It copies the subject's install unit (its plugin, its skill, the `CLAUDE.md`, or the file) once per arm, with only the subject different between the two, and prints `arms.json`. On `error:`, stop and show it.

With `judge=<provider>/<model>`, resolve the judge as "1. Resolve the panelists" of `<skill>/../rt-code-review/panel.md` resolves the other panelist. A Claude judge takes the short form, such as `judge=sonnet`.

**Done when** `arms.json` is written and, with `judge=<provider>/<model>`, the judge's provider, model and effort option are known.

## 2. Find or draft the cases

The cases are in the subject's repo, in the format of [`case-format.md`](case-format.md). Read the `Covers` line of every `evals/*/*/case.md` and `evals/private/*/*/case.md`: a case applies when one of its paths is the subject, sits inside it or holds it. With several skills, that must be true of each of them. Use every case that applies.

When none applies, draft them:

1. Ask the user one question: what should the subject make an agent do better? Their answer is what counts as success.
2. Draft the cases as "Drafting a case" in `case-format.md` says.
3. Show each draft's `case.md`, `prompt.md`, `plain-prompt.md` when it has one, its `commands/`, answer key or rubric, and the fixture's file list with the files that matter to the job, with `send_to_user` (in the reply outside T3). Ask the user to approve them or say what to change, and whether a fixture holds code that must stay private. Revise until they approve.
4. Write the approved cases, with a `results.md` that holds only the table header.

A Caller case needs the baseline's copy of the plugin: with `base=none`, stop with one sentence that asks for `base=<ref>`, or for a User case when there are several skills.

**Done when** every case to run has the files `case-format.md` requires, and the user has approved every new case.

## 3. Check the blinding

Run `<runner> check <run folder> <case dir>` for each case. It lists each banned word (`eval`, `test`, `judge`, `rubric`, `score` and the others in `runner.py`) that a run would see:

- `stop:` lines are in a name that the run's paths show (the project, the plugin, the installed subject) or in a User case's prompt or plain prompt. Show each one to the user with a rewording, and run the check again once it is fixed.
- `review:` lines are in the names and text of the fixture and of the case's `commands/`, or in the commit messages and branch names of the repos the fixture builds. A hit passes when it is the project's own ordinary content, such as a `Tests/` folder or a `test` script. A hit that tells the run what is measured, such as a comment on a planted bug or a note about the eval, gets the same treatment as a `stop:` line.

The subject's own names and text are never checked: they are what the eval measures.

**Done when** each case's check prints `clean`, or only `review:` lines that pass.

## 4. Run

In the subject's repo, record `git status --porcelain` and `git rev-parse HEAD`. Then, one case at a time, run `<runner> run <run folder> <case dir> --runs <N> --model <model> --timeout <minutes × 60>` as a background command, and wait for it (`t3_background_wait` inside T3). It builds a fresh project for every run, starts every run of both arms at once, saves each transcript, and prints a table of the runs.

After each case, run both git commands again. When either differs, stop and say: "A run changed the subject's repo, so the eval stopped." Show `git status --short`.

**Done when** every case's table lists every run of both arms.

## 5. Grade

Follow [`grading.md`](grading.md) for each case and then for the eval.

**Done when** every case has both arms' grades and its conclusion, the eval has both arms' grades and its conclusion, and every flag is listed.

## 6. Report and record

Write `<run folder>/report.md` with one `Write`:

```
# Eval: `<subject>`<, one per skill when there are several>

- Kind: <kind from arms.json>
- Variant: <short HEAD SHA><, with uncommitted changes>
- Baseline: <base ref> (<short SHA>) | none<; the subject does not exist at the base, when baseline_has_subject is false>
- Model: <model> · Runs: <N> per arm · Judge: <the judge's model, or "none" when no case has a rubric>
- Date: <YYYY-MM-DD>

## Conclusion: <Good | Needs more work | Inconclusive>

Baseline <grade>/10 · Variant <grade>/10. <One or two sentences: the rule that decided it, in terms of the cases.>

| Case | Entry | Baseline | Variant | Conclusion |
|---|---|---|---|---|

## Flags

- <label>: <flag>   (or "None.")

## <case>

<The answer-key table from grading.md, with its notes; the rubric's grades per criterion for each arm, the judge's ranking, your grades and whether you agree; then the runner's table of runs.>
```

Add one row to each case's `results.md`, as `case-format.md` defines it, with a one-line note on what decided the case's conclusion.

When the subject repo's current branch is not its default branch, commit the new case folders and the changed `results.md` files, and nothing else: `git add -- <paths>`, then `git commit -m "[evals] Record an eval of <subject>" -- <paths>`. Files in `evals/private/` are ignored and stay out. On the default branch, leave them uncommitted.

**Done when** `report.md` exists and every case's `results.md` has its new row.

## 7. Reply

Outside T3 (no `mcp__t3-code__` tools listed), open the report with `open` (Darwin) or `xdg-open` (Linux). Inside T3, the link in the reply opens it. Reply with only:

```
`<subject>` · base <base> · <N> runs per arm · <model>

Conclusion: <conclusion> · Baseline <grade>/10 → Variant <grade>/10

| Case | Baseline | Variant | Conclusion |
|---|---|---|---|

Flags: <only when any: one line each>
Committed: <the commit's short SHA, or "no: on the default branch">
Report: [report.md](<report path>)
```
