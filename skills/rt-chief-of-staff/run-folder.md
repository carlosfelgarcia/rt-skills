# Run folder

What [`render.py`](render.py) reads. Every file is in the wrap-up's run folder.

## `meta.md`

`- Key: value` lines:

| Key | Value |
|---|---|
| `Repo`, `Branch`, `Stack` | as in the findings file |
| `Start`, `Head` | the commit before step 2, and the last commit |
| `Threshold` | the `min=` value, or `default` when the user gave none |
| `Findings` | the path of each findings file, oldest first, with `, ` between them: the review's, then each re-review's |
| `Fixes` | `done`, `skipped: <reason>` or `stopped: <reason>` |
| `Comment audit`, `Test audit` | `done`, `nothing to audit`, `stopped: <reason>` or `not run` |
| `Comment decisions`, `Test decisions` | the path of the audit's `decisions.md`, when it wrote one |
| `Tests` | `passed: <command>`, `failed: <command>: <failure>` or `not run: <reason>` |
| `Stopped` | only when the wrap-up stopped early: one plain sentence on why |
| `Abandoned` | only when a step died: `<step>: <SHA>`, with `, ` between them |

## Other files

- `fix-<n>.md`, `comment-audit.md`, `test-audit.md`: each step agent's return, verbatim.
- `commits.md`: `### <step>`, then the step's commits as `- <short SHA> <subject>` lines, for each step that made any.
- `questions.md`: for each finding that needs the user, `### <ID>`, then `- **Ask:** <one or two plain sentences: what stops the fix, and the choices>`, `- **Suggest:**` and `- **Because:**`, its suggested answer as `Suggested answer` in [`decisions-file.md`](decisions-file.md) defines it. The script prints the IDs: a re-review's finding is `2.Q1`, where 2 is its file's place in `Findings`. An audit item brings its own question and suggested answer.
- `answers.md`: after the report, `### <ID>` for each item the user answered, then `- **Answer:**` (the user's, in short, or `Accepted the suggestion: <Suggest>`), `- **Result:**` (what was done, in one plain sentence) and `- **Commit:**` (short SHA or `none`).

Write `Ask`, `Suggest`, `Because` and `Result` in the **plain layer** that `../rt-code-review/plain-layer.md` defines.
