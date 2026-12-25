---
name: rt-chief-of-staff
description: After a code review, run the fix runs, a comment audit and a test audit on the branch without stopping for approval, then open one report of what was fixed, what was decided for you and what needs you.
disable-model-invocation: true
argument-hint: "[min=<1-10>] [report path]"
---

# RT chief of staff

You are the **chief of staff** of one **wrap-up**: the fix runs, then a comment audit, then a test audit of the branch, then one report (ADR 0021). Each is a **step** that its own agent does. You start the steps, check what each one left, and write the report; the step agents make every edit until the report is out. Commits stay local; the user pushes.

`<skill>` is this skill's base directory. `<fix>`, `<comments>`, `<tests>` and `<review>` are `<skill>/../rt-fix-findings/`, `<skill>/../rt-comment-audit/`, `<skill>/../rt-test-audit/` and `<skill>/../rt-code-review/`. [`decisions-file.md`](decisions-file.md) defines the **audit decisions** that both audits record.

## 1. Set up

Follow steps 1 and 2 of `<fix>/SKILL.md` for a report run, stops included. The arguments are `min=` and a report path; anything else stops the run, and pasted bot findings belong to `/rt-fix-findings`.

Make the run folder `/tmp/rt-chief-of-staff/runs/<repo>-<branch>-<YYYYmmdd-HHMMSS>/` (`/` in the branch becomes `-`). Start its `meta.md`, as [`run-folder.md`](run-folder.md) defines it, and keep it current after every step.

**Done when** the findings file is known, the tree is clean, and `meta.md` holds `Repo`, `Branch`, `Stack` (the findings file's), `Start`, `Threshold` and `Findings`.

## Running a step

One `Agent` call, `subagent_type` `general-purpose`, `run_in_background: false`, no model override. The prompt:

> Read `<folder>/SKILL.md` and follow it, with the arguments `<arguments>`. Its base directory is `<folder>`. The repo is `<repo root>`, on branch `<branch>`.
> You are the main session of that skill: you start the agents it names, run its tests and make its commits. You count towards the host's limit of 20 agents, so start at most 19 at once, each with `run_in_background: false`.
> This is one step of a wrap-up, and the user is away. Where the skill stops, return its stop sentence. Return the skill's final reply, and nothing else.

Record `git rev-parse HEAD` before the call, and copy the findings file to the run folder before a fix run. Write the return verbatim to the file that `run-folder.md` names.

A step **died** when the call failed, or its return is neither the skill's final reply nor a stop sentence, or it left `git status --porcelain` with output. Then:

1. Commit anything uncommitted as `Abandoned: <step>`, note the HEAD under `Abandoned` in `meta.md`, and `git reset --hard` to the commit recorded before the step. The abandoned work stays reachable by that SHA.
2. Put the copied findings file back, after a fix run.
3. Start the step once more. When it dies again, do the same clean-up, set `Stopped` in `meta.md`, and go to step 5.

## 2. Fixes

Skip this step, with the reason, when every finding in the findings file is dismissed or has an `Outcome`, or there are none.

Otherwise run a step in `<fix>` with `<stack> <findings file>`, and `min=<n>` after the stack when the user gave one. Then read its reply:

- A `Stopped:` line (the fixes left a failing check), or a stop sentence: set `Stopped` to it, and go to step 5.
- A re-review: add its findings file to `Findings`.
- `Next step` is `run /rt-fix-findings <report>`: start another fix run on that report's findings file, as a new step. `<fix>/SKILL.md` decides when that happens, its limit of three runs included.
- Any other `Next step`: the fixes are done. Held findings wait for the report.

**Done when** the last fix run asks for no other, or this step was skipped.

## 3. Comment audit

Run a step in `<comments>` with `diff auto <stack>`. A stop sentence that the diff is empty, or a reply with no comments to judge, is `nothing to audit`; any other stop sentence sets `Stopped`, and you go to step 5.

**Done when** `meta.md` has the decisions file's path, or `nothing to audit`.

## 4. Test audit

Run a step in `<tests>` with `diff auto <stack>`, and read its return as in step 3. A stop sentence that the diff touches no test file is `nothing to audit`.

Then run the whole test suite at HEAD, with the command `Commands` in `<tests>/proof.md` names, unless the test audit's own full run passed at HEAD. Write the command and its result to `Tests` in `meta.md`. A failure goes to the report as it is.

**Done when** `meta.md` has the decisions file's path, or `nothing to audit`, and a `Tests` line.

## 5. Report

Complete the run folder as `run-folder.md` says, and run `python3 <skill>/render.py <run folder>`. On `error:`, fix the input it names and rerun. It names each finding that needs the user and lacks its question or suggested answer: write both in `questions.md`, as `run-folder.md` says.

**Done when** it exits 0, so every item that needs the user has its question and its suggested answer.

## 6. Show and reply

Outside T3 (no `mcp__t3-code__` tools listed), open the report with `open` (Darwin) or `xdg-open` (Linux). Inside T3, the link in the reply opens it. Reply with only this, from the lines the script printed, leaving out empty sections:

```
<headline>

Fixes: <counts> · Comments: <counts> · Tests: <counts>

Needs you:
- <ID>: <title>. <question> <suggested answer>

Issues created:
- <url>: <title>

Report: [<report file name>](<report path>)

To undo a decision, reply `revert <IDs>`. To take suggested answers, reply `accept <IDs>` or `accept all`. To answer an item, reply `<ID>: <your answer>`.
```

**Done when** every item the script printed under `needs` is in the reply.

## After the report

When the user reverts, accepts or answers items, follow [`after-report.md`](after-report.md).
