# Auto

With `auto`, a diff audit edits without asking (ADR 0021). It replaces step 4 of [`SKILL.md`](SKILL.md), and adds to steps 3, 5 and 6. `<decisions>` is `<skill>/../rt-chief-of-staff/decisions-file.md`: read it now. It defines the item IDs, the statuses, the suggested answer, the second check and the shape of `decisions.md`.

## Step 3: candidates

Give each candidate in `candidates.md` its ID. One that the user reverted earlier, as `<decisions>` says, is **Kept** and leaves its batch. A test that fails at baseline is a **Needs you** item with the next free ID: leave the test and the product code as they are, in place of the fix that `Defects` in `proof.md` describes, because no review would read it.

## Step 4: second check

One `Agent` call, `subagent_type` `rt-skills:rt-test-auditor`, no model override. Its prompt: the stack, the repo root, `BASE`, `PRE_AUDIT`, the path of `candidates.md`, then "You are the second check. Read `<skill>/auditor-brief.md` (Second check), `<skill>/judging.md`, `<review folder>/rules/test.md`, `<review folder>/stacks/<stack>/test.md` and `<review folder>/stacks/<stack>/stack.md`, then follow them. Return the table in the shape the brief defines, and nothing else." Treat its answer as `<decisions>` says. A test that is Needs you leaves its batch, and so does a seam, fixture or helper that it uses.

**Done when** every candidate has `Agree`, or is Needs you.

## Step 5: edit

The agreed batches are the approved ones. Every test of a **held** batch is **Needs you**, with the failure. When the full run at the end fails, find the batch that causes it, `git revert` its commit, hold it, and run the suite again.

Then write `<run folder>/decisions.md` as `<decisions>` defines it.

**Done when** step 5 of `SKILL.md` is done, every candidate and baseline failure has its item, and every Needs you item its suggested answer.

## Step 6: report

The first line says `diff audit, auto`, `Defects` is left out, and `Next step` gives way to:

```
Needs you:
- <ID> `<file:line>` <test>: <its question> Suggested: <its Suggest>, or No suggestion: <its Because>

Decisions: <n> decided, <n> need you, <n> kept · <path of decisions.md>

To undo one, reply `revert <IDs>`.
```
