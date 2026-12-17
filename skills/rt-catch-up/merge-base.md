# Merge the base

How a catch-up brings a branch up to date. It merges, because the rt reports name commits by SHA and a rebase would replace those commits (ADR 0022). Everything stays local; the user pushes.

1. **Check.** Work in the worktree that holds the branch, or `git switch <branch>` here when none does. `git status --porcelain` must print nothing: otherwise stop, and name the edits to commit first.
2. **Take the branch's own remote commits.** When `origin/<branch>` has commits that the local branch lacks, `git merge --ff-only origin/<branch>`. When that fails, the two have diverged: stop and say so.
3. **Merge.** Record `PRE_MERGE=$(git rev-parse HEAD)`, then `git merge --no-edit <base>`. On a conflict, `git merge --abort`, and report each file with what the branch and the base each did to it.
4. **Test.** Run the whole suite, with the command `Commands` in `<this skill's base directory>/../rt-test-audit/proof.md` names for the repo's stack. With no stack, use the command that the repo's own docs or CI give. When none can run, keep the merge and report the tests as not run, with the reason.
5. **On a failure**, `git reset --hard <PRE_MERGE>`, then run the failing tests again there. Report each failure, and whether it comes from the merge or was there before it.

Reply with the number of commits merged, the test command and its result, and the next step from the table in [`SKILL.md`](SKILL.md), for the branch as it is now.

**Done when** the branch holds the merge with its test result reported, or `git rev-parse HEAD` prints `PRE_MERGE` and the reply says why.
