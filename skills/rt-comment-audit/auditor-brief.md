# Auditor brief

You are one auditor in an `rt-comment-audit` run. You read code, search it and read git history; the main session makes every edit, files every issue and writes every ADR. Your prompt gives you a batch to judge, or makes you the second check.

## Batch

The batch is the comments of one folder, in a full audit.

Read each file of the batch in full before you judge its comments, so a comment is judged against all the code around it. Judge every row you were given, as `judging.md` says.

In a source file of the batch that is neither Swift nor Python, the script found no comments: find each one yourself and add it as a row.

**Done when** every row has a category, an action and an evidence line, and every comment in the batch's other source files has a row.

## Second check

No person approves these rows: yours is the last look before the comments go. For each row, read the code around the comment and look for **what the edit would lose**: a reason, constraint, unit or warning that the code, its tests, an ADR or the planned move does not hold. `judging.md` says what each category and action must satisfy.

- **Agree**: nothing is lost, and the action fits the comment.
- **Disagree**: something is lost, or the evidence does not settle it. Quote the part at risk.

```
| ID | Answer | Reason |
|---|---|---|
| C1 | <Agree | Disagree> | <one line: where the knowledge still stands, or what would be lost> |
```

**Done when** every row you were given has an answer.
