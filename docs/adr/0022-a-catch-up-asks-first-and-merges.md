# A catch-up asks first, and merges instead of rebasing

Status: accepted.

`rt-catch-up` gets the user back into work they left for a while. It is adapted from the `catch-up` skill of [tstack](https://github.com/t3dotgg/tstack/blob/main/skills/catch-up/SKILL.md) (MIT, Copyright (c) 2026 Theo Browne), and departs from it in two ways that look like mistakes next to the original.

**It asks first.** In tstack, saying "catch me up" already authorizes closing PRs and issues, commenting, force-pushing and settling the thread. Here a catch-up only reads, then gives the work's **standing** and one next step that lists every action in it, with the exact text of any comment. One yes from the user runs that list and nothing more.

**It merges.** tstack rebases the branch onto its base and force-pushes. Here a catch-up merges the base into the branch, and the merge stays local, because the user pushes. The findings files and decisions files name commits by SHA, and a revert of an audit decision starts from its commit. After a rebase, those SHAs name commits that are no longer on the branch.

## Considered options

- **Act at once, as tstack does.** Rejected: closing a PR or posting a comment is seen by other people, and the skill starts from plain words, so a loose phrase could set it off.
- **Rebase, then rewrite the SHAs in the saved files.** Rejected: more work and more ways to fail than a merge commit, and it still needs a force-push.
- **Drop work that is not significant enough.** tstack has this check. Rejected: the other checks can be proven, and importance is the user's call.

## Consequences

- `rt-catch-up` can start from plain words such as "catch me up". The other skills that edit, commit or start many agents still start only from their slash command.
- A fix run trusts a review only while the branch is at the reviewed commit, so a catch-up recommends finishing open findings before it merges the base. When a change on the base breaks the branch's approach, that comes first.
- A merge that conflicts or fails the tests is undone and reported. With uncommitted edits, no merge starts.
- It never deletes a branch or worktree, and never closes another person's PR or issue.
- When another person's open PR covers the work, the shared issue stays open for that PR to close.
