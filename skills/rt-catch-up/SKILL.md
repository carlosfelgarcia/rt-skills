---
name: rt-catch-up
description: Catch-up on one piece of work the user left for a while: what it is, whether it is done, to drop or to continue, and one next step. Use when the user says "catch up" or "catch me up".
argument-hint: "[PR number | branch]"
---

# RT catch-up

A **catch-up** gets the user back into one piece of **work** (a goal, with its branch, PR and issue), or out of it when it is no longer needed. Steps 1 to 4 only read: `git fetch` is the one command that writes. The reply names one next step, and the user's yes to it starts step 5 (ADR 0022).

## 1. Resolve the work

| Argument | Branch | PR |
|---|---|---|
| None | the current one | the newest of `gh pr list --head <branch> --state all`, and in T3 of `list_thread_pull_requests` |
| PR number | its `headRefName` | that PR |
| Branch | that one | the newest, as above |

Read from the PR: `number,title,url,state,isDraft,author,baseRefName,headRefOid,mergedAt,reviewDecision,statusCheckRollup,closingIssuesReferences`. The **base** is `origin/<baseRefName>`, or `origin`'s default branch with no PR. The work is **the user's** when the PR's author is `gh api user --jq .login`, or when there is no PR.

The goal comes from this thread, then the PR's body, the issue and the commits. The issue is the one the PR closes, or the one that the branch, PR title or commits name: `#263` or `660-` on GitHub, `wwj-222` in Jira, read with the Atlassian tools. A tracker that cannot be reached goes in the reply as `issue not read: <reason>`.

Stop with one sentence when the argument is neither a PR nor a branch, or when there is no PR, no issue, no commit off the base and no uncommitted edit.

**Done when** the goal fits in one sentence, and the branch, base, PR and issue are each known or known to be absent.

## 2. Gather the facts

Run `git fetch origin`, and with a PR `git fetch origin pull/<n>/head`. `<head>` is the local branch, or the fetched PR head when there is no local branch. Then find each of these:

- **Leftovers**: uncommitted edits (`git status --porcelain` in the worktree that holds the branch, from `git worktree list`), and commits that neither the PR nor the base holds (`git log --oneline <head> --not <headRefOid> <base>`).
- **Problem**: whether the goal is already met, or its code is gone, at the base. Read the code there with `git show <base>:<path>`. A commit title is a lead; the code is the evidence.
- **Other people's PRs**: an open or merged PR by someone else with the same goal. Search by the issue key and the goal's main words (`gh pr list --state all --search`), and by the files the branch changes (`gh pr list --json number,title,author,url,files`). Read the diff of each match.
- **Base changes**: the commits behind (`git rev-list --count <head>..<base>`), conflicts (`git merge-tree --write-tree --name-only <base> <head>` exits 1), and whether the approach still fits: in `git diff <head>...<base>`, look for changed APIs, new rules, and moved or deleted paths that the branch relies on. A clean merge does not prove the fit.
- **PR state**: failing checks, and review comments nobody answered.
- **rt reports**: below.

### rt reports

The rt-skills leave their reports in `/tmp`. Match them by branch, because a worktree changes the `Repo` name:

```
grep -rlxF --include='*.findings.md' --include=meta.md --include=decisions.md -- "- Branch: <branch>" /tmp/rt-code-review /tmp/rt-chief-of-staff /tmp/rt-comment-audit /tmp/rt-test-audit 2>/dev/null
```

Ignore `/tmp/rt-code-review/runs/`, and any report whose `Head` (in a `decisions.md`, the end of `Range`) is not a commit here (`git cat-file -e <sha>^{commit}`). From the rest:

- **Review**: the newest `.findings.md`. An **open finding** is not dismissed (Refuted, Not worth fixing, or origin Before the fix run) and has no `Outcome`. A **held finding** has `Outcome: Held`.
- **Wrap-up**: the newest `/tmp/rt-chief-of-staff/runs/*/meta.md`, with its `Head`, `Tests` and `Stopped`.
- **Waiting for the user**: held findings, and `Needs you` items of a `decisions.md`, less the ones answered in the wrap-up's `answers.md`.
- **Unread commits**: `git log --first-parent --no-merges --oneline <read>..<head>`, `<read>` being the later `Head` of the review and the wrap-up. When `<read>` is not an ancestor of `<head>`, the branch was rewritten since: say so, and count every commit as unread.

With no report, write `no review found`: `/tmp` gets cleared, so a review may have run.

**Done when** each of the six has a fact with its evidence (a commit, `file:line` or URL), or the reason it could not be read.

## 3. Settle the standing

The first matching row is the work's **standing**:

| Fact | Standing |
|---|---|
| PR merged, no leftovers | **Done** |
| PR merged or closed, with leftovers | **Continue** |
| PR closed | **Drop** |
| The base already meets the goal, or no longer has the code it was about | **Drop** |
| Someone else's PR meets the whole goal, and is merged or further along | **Drop** |
| Anything else, or evidence that can be read two ways | **Continue** |

Work that looks unimportant is still Continue: give the facts, and leave its importance to the user.

### The next step

For Done and Drop, it is the list of actions under `Actions` in [`close-out.md`](close-out.md) that apply. For Continue, it is the first matching row. For someone else's PR, it is a suggestion in words, with no actions.

| Fact | Next step |
|---|---|
| A base change breaks the approach | Rework it: name the change and the smallest rewrite |
| Uncommitted edits | Finish and commit them: say what they are |
| Open findings | The user types `/rt-chief-of-staff`, or `/rt-fix-findings` when a wrap-up already ran |
| Items waiting for the user | Ask the most important one, with its choices, and count the rest |
| Commits behind the base | Merge the base and run the tests, as [`merge-base.md`](merge-base.md) says |
| Part of the goal is not built | Build the next part: name it |
| A failing check, or an unanswered review comment | Fix or answer it: name it |
| No review found, or unread commits, in a repo that matches a stack in `<this skill's base directory>/../rt-code-review/stacks/` | The user types `/rt-code-review` |
| Reviewed, with no wrap-up | The user types `/rt-chief-of-staff` |
| Commits not pushed, or no PR | The user pushes and opens the PR |
| Anything else | What the PR waits for: a reviewer, a check or the user's merge |

Open findings come before the merge because a fix run trusts a review only while the branch is at the reviewed commit. Only the user can start the slash commands.

**Done when** one standing and one next step are chosen, each from its first matching row.

## 4. Reply

Reply with only this, in plain words that the user can scan in 15 seconds. Leave out a link that does not exist.

```
**<the work, in a few words>: <Done | Drop | Continue>**

**What this is:** <one sentence: the problem, and why it still matters or no longer does>
**Where it's at:** <PR link, issue link and latest rt report link, each with its state; what is built; commits behind; unread commits>
**What's left:** <1 to 3 bullets; "Nothing" for Done>
**Next step:** <one step, with the reason it comes first>

Say yes and I will:
1. <action, naming the exact PR, issue, process or branch>
```

For Drop, `What's left` gives the evidence instead, and names any leftovers. A comment to be posted appears under its action in full. Leave out the `Say yes` list when the next step is the user's: a slash command, a question, a push or a merge of the PR. When the change itself is hard to recall, add that "walk me through it" shows it.

End the turn and wait for the answer.

## 5. On the user's yes

A yes covers the listed actions, and nothing more. First read the PR's state and head, the branch's head and `git status --porcelain` again: when one changed since the reply, say what changed and give a new next step.

- Done or Drop: follow [`close-out.md`](close-out.md).
- Merging the base: follow [`merge-base.md`](merge-base.md).
- Any other step: do it in the worktree that holds the branch, in local commits in the repo's style. The user pushes.

**Done when** every listed action is done or reported as failed with its reason.
