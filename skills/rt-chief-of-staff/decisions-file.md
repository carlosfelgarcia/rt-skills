# Decisions file

An audit that runs with `auto` writes `decisions.md` in its run folder. It holds each **audit decision** (a change the audit made without asking) and each item it left alone. The chief of staff's report and every revert read it.

````
# Decisions: <comment audit | test audit>

- Repo: <repo folder name>
- Branch: <branch>
- Range: <PRE_AUDIT>..<HEAD>

### <ID>
- **Status:** <Decided | Needs you | Kept>
- **Title:** <plain, under 10 words: what was done, or what was found>
- **Did:** <Decided only: Deleted | Moved into the code | Recorded in an ADR | Filed an issue | Rewrote | Merged into another test>
- **Why:** <one or two plain sentences>
- **Ask:** <Needs you only: the question the user must answer, with the choices>
- **Suggest:** <Needs you only: the suggested answer, as below>
- **Because:** <Needs you only: its reason, as below>
- **Where:** `<path>:<line>`
- **Commit:** <Decided only: short SHA, or none when the item changed no file>
- **Issue:** <url, when one was filed>
- **Original:**
  ```<language>
  <the comment, or the whole test, verbatim>
  ```
````

- **IDs.** `C1`, `C2`, … for comments, in the order of the judgements table; `D1`, `D2`, … for tests, in the order of `candidates.md`.
- **Which items.** Every comment in the judgements table except a `keep: directive`, and every test in `candidates.md`. A baseline defect is an item too: **Needs you**.
- **Lines.** `Where` is the item's place at PRE_AUDIT, before any edit.
- **Plain words.** `Title`, `Why`, `Ask`, `Suggest` and `Because` are the **plain layer** of `<review folder>/plain-layer.md`: the reader knows the app but not its code.
- **Fences.** When the original has a line of three backticks, fence it with four.

## Status

- **Decided**: the change is committed.
- **Needs you**: the audit could not settle it, so the code stands as it was.
- **Kept**: it stays for a reason that needs no answer, such as an exception.
- **Reverted**: was Decided, and the user had it undone. Only a revert writes it, with a `- **Reverted:** <short SHA>` line.

## Suggested answer

Every item that needs the user, a held finding in `questions.md` or a Needs you item here, carries a **suggested answer** from whoever wrote its `Ask`: the one choice of the `Ask` you would make, so the user can take it with one word.

- `Suggest` is that one choice, in a few words, such as `Leave it` or `Split the loader out`. `Because` is one plain sentence on why it beats the other choices.
- When the choice turns on something only the user knows, such as a product intent or a deadline, `Suggest` is `none`, and `Because` names that fact.
- Write it in the same pass as the `Ask`, from the item and the code it cites, read at HEAD. The item waits because the evidence ran out; the suggestion weighs the evidence there is, and digging further is the work of an answer.
- When the second check disagreed, suggest the side with the stronger case.

The suggestion stays a suggestion: the code stands as it was until the user answers.

## Second check

Before its first edit, the audit gives every item it would change to one read-only agent, the **second check**, which stands in for the user's approval. The item goes ahead only when the second check returns `Agree` for it. On `Disagree`, or with no line for it, the item is **Needs you**, with the disagreement in `Why`. When the agent fails, start it once more; when it fails again, every item is Needs you, because no second check ran.

## Commits

The body of each commit an `auto` audit makes lists its decisions, one per line: `<ID>: <path>`.

## Items the user reverted earlier

A revert commit has a trailer, `Reverts-audit-decision: <ID>`, so the branch itself remembers it. Before the second check, read `git log BASE..HEAD --grep='^Reverts-audit-decision:' --format=%H` and `git show` each commit. A comment or test that one of them put back, and that still stands, is **Kept**: `You reverted this earlier.`

## Revert

Undo each ID the user names. All of them go in one commit.

1. Read the item. Only a **Decided** item can be reverted; name any other in the reply.
2. Put the original back. Read `git show <Commit>` first: when the commit holds only items being reverted, `git revert --no-commit <Commit>`; otherwise restore this item's lines alone, from `Original` and that diff. For a test, also restore each fixture, helper and test-only seam it needs. When later commits moved the code, place it beside the same code as before. An ADR goes only when every comment it absorbed is reverted.
3. Run the tests of the files you changed, with the command `Commands` in `rt-test-audit/proof.md` names. For a comment put back with no code change, skip them. On a failure you cannot repair within this item, take the item out of the commit and say why.
4. Commit in the repo's commit style, with one `Reverts-audit-decision: <ID>` trailer per item.
5. Close an item's issue when no Decided item still shares it: `gh issue close <number> --comment "The comment is back in the code."`, or the same in the repo's tracker.
6. Set each item's `Status` to `Reverted`, and add its `Reverted` line.

**Done when** every ID the user named is Reverted, or the reply says why not, and `git status --porcelain` prints nothing.
