# Close out

How a catch-up ends work that is Done or Drop.

## Actions

List the ones that apply, in this order:

1. **Close the PR**, when it is open and the user's, with a one-line reason.
2. **Comment on the other PR**, when the work is dropped for someone else's open PR: link the user's PR, say it was closed in favor of theirs, and ask them to tell the user if theirs will not merge.
3. **Close the issue**, when it is open, the user opened it or it is assigned to them, and the problem is gone: the merged work or the base solves all of it. Otherwise it stays open, and the reply says why: someone else's open PR will close it, or the problem is still there. In Jira, name the status it moves to.
4. **Stop processes** that this thread started and that still run, such as a dev server or a watcher, each named by its recorded task ID or PID.
5. **Settle the thread**, in T3.

The branch, its worktree and any leftovers stay as they are.

## Run them

In the same order:

- Close a PR with `gh pr close <n> --comment`, and a GitHub issue with `gh issue close <n> --reason <completed | "not planned"> --comment`. Move a Jira issue with the Atlassian tools.
- Post each comment as the reply showed it. Check that the command returned its URL.
- Before stopping a PID, check that its command line is still the one this thread started.
- In T3, call `unwatch_pull_request` for a PR this thread watches. Settle with `t3_thread_organize` as the last tool call, and only when every other action worked.

Reply with one line per action: what was done, with its link, or why it failed. After a failure, say that the thread is not settled.

## Comment shape

Every comment opens with who wrote it. On GitHub:

```
> [!NOTE]
> 🤖 **<model name> on behalf of <the user's login>**

<the comment>
```

In Jira, the first line is `🤖 <model name> on behalf of <the user's name>:`.
