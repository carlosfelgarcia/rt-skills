# After the report

The wrap-up's run folder still holds the state: work from it, and update the same report. The user can revert, accept and answer in one message. Do the reverts first.

Before either, `git status --porcelain` must print nothing: when the user has uncommitted work, ask them to commit it first.

## Revert

Follow the `Revert` section of [`decisions-file.md`](decisions-file.md) for the IDs the user named. The decisions files are the ones `meta.md` names.

## Accept

`accept <IDs>` answers each named item with its suggested answer; `accept all` does it for every item that still waits. The answer is the item's `Suggest`, recorded as `Accepted the suggestion: <Suggest>`, and it joins the user's other answers below. An item whose `Suggest` is `none` stays waiting: name it in the reply, with its `Because`.

## Answers

For all the answers, accepted ones included, start one step agent, as `Running a step` in [`SKILL.md`](SKILL.md) says, with this prompt in place of the skill one:

> The repo is `<repo root>`, on branch `<branch>`, stack `<stack>`. The user answered these items of a wrap-up: <for each: the ID, its full block from the findings file or decisions file, the question, and the user's answer, verbatim>.
> Do what each answer asks, with the smallest change that does it, one commit per item in the repo's commit style. Then run the tests of the files you changed, with the command `Commands` in `<tests>/proof.md` names. Make one repair on a failure; when it still fails, revert that item's commit.
> Return one line per item: the ID, what you did in one plain sentence, and its commit or why there is none. Then the test command and its result.

An answer that asks for no change, such as "leave it", needs no agent. An answer too large for one commit, such as a redesign, is the user's call: say so, and recommend doing it as its own work with a new `/rt-code-review`.

Write each item to `answers.md`.

## Update

Set `Head` in `meta.md`, set `Tests` from the newest test run when one ran, add the new commits to `commits.md` under `### After the report`, and rerun `render.py`. Reply with each ID and what was done in one line, the issues closed, the test result, and the report link. When an answer changed production code, add that no review has read it yet, and name `/rt-code-review`.

**Done when** every ID in the user's message, and every item `accept all` covered, is in the reply, and the report is rendered again.
