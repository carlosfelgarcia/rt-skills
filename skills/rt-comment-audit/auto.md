# Auto

With `auto`, a diff audit edits without asking, and commits (ADR 0021). It replaces steps 4 and 5 of [`SKILL.md`](SKILL.md) and adds to its step 6. `<decisions>` is `<skill>/../rt-chief-of-staff/decisions-file.md`: read it now. It defines the item IDs, the statuses, the suggested answer, the second check and the shape of `decisions.md`.

## 1. Sort the rows

Give each row of `judgements.md` its ID. Then, the first matching row of this table:

| Row | Item |
|---|---|
| `keep: directive` | none |
| The user reverted it earlier, as `<decisions>` says | Kept |
| `keep: exception` | Kept |
| `keep: unsure` | Needs you: ask its open question |
| An action that files an issue, in a repo with no `docs/agents/issue-tracker.md` | Needs you: ask where its issues go |
| Any other | goes to the second check |

**Done when** every row is in one line of the table.

## 2. Second check

One `Agent` call, `subagent_type` `rt-skills:rt-comment-auditor`, no model override. Its prompt: the stack, the repo root, the rows that go to the second check, with their IDs, then "You are the second check. Read `<skill>/auditor-brief.md` (Second check) and `<skill>/judging.md`, then follow them. Return the table in the shape the brief defines, and nothing else." Treat its answer as `<decisions>` says.

**Done when** every row has `Agree`, or is Needs you.

## 3. Edit and commit

Apply the agreed rows as [`edits.md`](edits.md) says, with these commits:

1. Every plain `delete`, in one commit.
2. Each move into the code, in its own commit.
3. Each ADR, with the deletions of every comment it absorbs, in its own commit.
4. Each issue: file it first, then delete its comments, in one commit per issue. When filing fails, the comment stays and is **Needs you**, with the error. An `issue: <title>, keep until done` row files the issue and commits nothing.

After the last move, run the tests as `edits.md` says. Where `edits.md` copies a moved file back, `git revert` that move's commit in its place, and its item is **Needs you**, with the failure.

**Done when** every agreed row is Decided, with its commit and any issue URL, or Needs you, and `git status --porcelain` prints nothing.

## 4. Record

Write `<run folder>/decisions.md` as `<decisions>` defines it.

**Done when** every row of `judgements.md`, less the directives, has its item, and every Needs you item its suggested answer.

In the reply of step 6, the first line starts with `diff audit, auto`, the category table's `Kept` row adds `<n> need you`, and `Uncommitted` and `Next step` give way to:

```
Needs you:
- <ID> `<file:line>`: <its question> Suggested: <its Suggest>, or No suggestion: <its Because>

Decisions: <n> decided, <n> need you, <n> kept · <path of decisions.md>

To undo one, reply `revert <IDs>`.
```
