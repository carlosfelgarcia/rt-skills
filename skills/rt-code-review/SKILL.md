---
name: rt-code-review
description: Review a change in a Swift app or pipeline package with four reviewers and a verifier per finding, then open an HTML report that shows every change before and after. Add `panel` to review with two model families that verify each other.
disable-model-invocation: true
argument-hint: "[PR number | ref] [stack] [panel[=<provider>/<model>]]"
---

# RT code review

Four reviewers judge one **target** in parallel, one lane each (Architecture, Test, QA and Simplicity), using the rule sets of its **stack** (a folder in [`stacks/`](stacks/)). Alongside them, a change summariser writes the **change summary**: a **change entry** for each behavior change, before and after. A **verifier** then checks every finding and its **score**. Each entry and finding opens with a **plain layer** and a **scenario**, for a reader who knows the app but not its code ([`plain-layer.md`](plain-layer.md), ADR 0019). `<skill>` below means this skill's base directory.

## 1. Resolve the target

A `panel` or `panel=<provider>/<model>` argument, in any place, starts a **panel**: take it out, then follow [`target.md`](target.md) with the rest. When no stack matches, or several do, stop, say which matched, and ask for the stack as an argument. When `rt-fix-findings` starts a **re-review**, add `Re-review: yes` to the target block: BASE is then the commit before its fix run (ADR 0010).

**Done when** the target block is complete, as `target.md` defines it.

In a panel, follow [`panel.md`](panel.md) now, in place of steps 2 and 3.

## 2. Start the agents

One `Agent` call each, in waves as step 3 defines, no model override, or `model: "opus"` when `rt-fix-findings` asks for it. Every prompt is: the target block, a role line, then "Return <what> in the shape the file defines, and nothing else."

| Agent (`subagent_type`) | Role line: "You are the <role>. Read …, then follow them." | Returns |
|---|---|---|
| Architecture, Test, QA and Simplicity reviewer (`rt-skills:rt-reviewer`) | `<skill>/reviewer-brief.md`, `<skill>/score.md`, `<skill>/plain-layer.md`, `<skill>/stacks/<stack>/stack.md`, and the lane's rule files `<skill>/rules/<lane>.md` and `<skill>/stacks/<stack>/<lane>.md`, `<lane>` being `architecture`, `test`, `qa` or `simplicity` | `findings`; for the QA reviewer of a first review, `findings and await tables` |
| Change summariser (`rt-skills:rt-change-summariser`) | `<skill>/change-summariser.md`, `<skill>/plain-layer.md` and `<skill>/stacks/<stack>/reversibility.md` | the change summary |

**QA shards.** In a first review, count the added lines in **production files**: every changed file except tests and generated files. When the count is above the shard size, 600 added lines (a starting point to tune), split the production files into **QA shards**, and start one QA reviewer per shard. Take the files in path order, one type's files at a time, and start a new shard when the next type would take the current one above the shard size. All the files that declare or extend one type go in the same shard: find them with the target block's search command, such as `(class|struct|actor|enum|protocol) <Type>\b` and `extension <Type>\b`. A type above the shard size gets a shard to itself. Each shard's prompt adds, before the return line: "Your files: <list>. Report findings and await tables only for these files. Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it. An issue caused only by changes in other files belongs to the shard that holds them: leave it out."

**Coverage.** In a first review whose stack's `setup.md` has a `Coverage` section, start the other agents first, follow that section while they work, and then start the Test reviewer, with the `Coverage:` line that the section adds to the target block.

In a re-review, `rt-fix-findings` passes a **fix context**. Add its header and the rows of its highest `Run` to each reviewer's prompt before the return line. Start the Simplicity reviewer only when one of those rows is Fixed and has an `S` ID, or a `B` ID and a `What` that asks for simpler code (ADR 0023).

**Await tables.** In a first review, cut the `## Await tables` section off each QA reviewer's return and keep it for step 4; the rest is its findings. Compare the functions that the sections of all QA reviewers name with the `async` functions that have a body and are declared on the diff's added lines in production files (in Branch work, every line of an untracked file is added). Protocol requirements have no body. This check is a floor: a reviewer also tables functions whose body changed. For the ones not named, start one **follow-up** QA reviewer, once, with "Return await tables for these functions: <list>, and the findings in them." before the return line. A function still not named when it has returned or failed is **missing**.

**Done when** every agent has returned, and, in a first review, every production file is in exactly one shard (when sharded) and every such `async` function has an await table or is missing.

## 3. Verify findings

Give each finding its **finding ID**: `A`, `T`, `Q` or `S` for the lane, then 1, 2, … in the reviewer's order. The QA lane numbers on across its reviewers: the shards in the order of the shard list, then the follow-up. Skip to step 4 when there are none.

Start one `rt-skills:rt-verifier` per finding, with the model override of step 2, in **waves**: a wave is one message that starts at most 20 agents, and the next wave starts when every agent of the one before has returned. Prompt: the target block; "You are the verifier. Read `<skill>/verifier-brief.md`, `<skill>/score.md`, `<skill>/plain-layer.md` and `<skill>/stacks/<stack>/stack.md`, then follow them."; the finding's block exactly as returned, less its `Origin` line; "Return your verdict in the shape the brief defines, and nothing else." Never add a fix context.

A verifier is **refused** when its start call returns an error and no agent output, as when the host's limit on concurrent agents is reached. Start each refused verifier once more, in a later wave.

A finding's **status** is its verdict, with its proof for Confirmed and Regraded, such as `Regraded (Proven)`. Not worth fixing and Refuted are **dismissed**, and so, in a re-review, is a finding whose origin is Before the fix run. A finding is **Unverified** when its verifier ran and failed, returned a block missing a line its verdict needs, or was refused twice.

**Host probes.** For each Unproven finding, run its probe only when `stack.md` has a `Host probes` section and the probe keeps its limits. One at a time, write it to `/tmp/rt-code-review/probes/<ID>.<ext>`, run it as that section says, and compare the output with `Expect` only. Record:

````
- **Result:** <Confirmed: a run printed Expect | Refuted: every run printed something else | Unproven>
- **Reason:** <only when Unproven: no Host probes section, limits broken, an early error or a timeout>
- **Run:** <each command and its output, in fenced blocks; leave out when none ran>
````

**Done when** every finding has a verdict, is Unverified, or has a probe result.

## 4. Render

In `/tmp/rt-code-review/runs/<repo>-<branch or prN>-<YYYYmmdd-HHMMSS>/` (`/` in the branch becomes `-`), write each file with one `Write`, agent text verbatim:

- `meta.md`: `- Key: value` lines for `Target` (one line), `Repo` (folder name), `Branch` (PR mode: headRefName), `Mode`, `Stack` (as in the target block), `Stack settings` (one line), `Base`, `Head` (PR mode: HEAD_SHA), `PR` (the PR URL, when the target block has it), `Uncommitted` (`yes` when Branch work reviewed uncommitted or untracked files), `Coverage` (when the target block has it), and `Re-review: yes` in a re-review.
- `summary.md`.
- `findings.md`, when there are findings: per ID in order, `=== <ID> finding` and its block, `=== <ID> verdict` and its block (when the verifier returned one), `=== <ID> probe` and its result (Unproven only).
- `fix-context.md`, in a re-review: every row `rt-fix-findings` passes.
- `qa-tables.md`, in a first review: every `## Await tables` section, in the order of step 3's QA reviewers.

Run `python3 <skill>/render.py <run folder>`. It writes the report and the **findings file** ([`findings-file.md`](findings-file.md)), links each finding to the change entries that list its file, and prints both paths and one status line per finding, with its **origin** in a re-review. On `error:`, fix the named input and rerun.

**Done when** it exits 0.

## 5. Show and reply

Outside T3 (no `mcp__t3-code__` tools listed), open the report with `open` (Darwin) or `xdg-open` (Linux). Inside T3, the link in the reply opens it. When `rt-fix-findings` started this review, stop here. Otherwise reply with only:

```
<target> · stack: <stack> (<detected | argument>) · <reversibility level>

| Reviewer | Blocking | Should-fix | Nit | Dismissed |
|---|---|---|---|---|
| Architecture | n | n | n | n |
| Tests | n | n | n | n |
| QA | n | n | n | n |
| Simplicity | n | n | n | n |

Await tables missing: <only when any: the missing functions, as `file:function`>
Coverage: <only when the target block has it: its value>

Blocking:
- <ID> (<score>/10) [<reviewer>] `file:line`: <What sentence>

Reversibility: <only when not Revert-safe: one line per trigger>

Report: [<report file name>](<report path>)
```

Counts use scores after step 3 and leave out dismissed findings. Write "Blocking: none" when empty.
