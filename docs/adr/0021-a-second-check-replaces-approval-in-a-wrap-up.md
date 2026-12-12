# A second check replaces the user's approval in a wrap-up

Status: accepted.

After a code review, the user ran the same steps by hand every time: fix runs until nothing was left to fix, a comment audit and a test audit, approving each audit's list on the way. `/rt-chief-of-staff` now runs them all as one **wrap-up** and reports once at the end. Both audits were built to wait for the user's approval before they edit. With `auto`, which a wrap-up uses, they do not wait. A second agent checks the whole list before the first edit, and an item it disagrees with stays as it is and goes to the user. Every change made this way is an **audit decision**, with an ID, its original text and its commit, so the user can have any one of them reverted.

The fix runs come first, then the comment audit, then the test audit. A fix run trusts the review's verdicts only while the branch is at the commit that was reviewed. An audit commit before it would send every finding to a verifier again, and no audit would read the comments that the fixes add. Comments come before tests because a comment audit can add a test.

## Considered options

- **Keep the approval, and ask once for both audits.** Rejected: the user must still be there in the middle of the run, which is the cost the wrap-up removes.
- **Edit with no second check, and rely on reverts.** Rejected: no review runs after the audits, so a wrong deletion would be found only by a user who reads every item.
- **Comments first, then fixes, then tests.** This was the order first asked for. Rejected for the reasons above.
- **One commit per audit decision.** Rejected: it can add dozens of commits to a branch. Plain comment deletions share one commit, each other comment change has its own, and tests keep one commit per batch. The saved original text makes a revert of one item possible.

## Consequences

- An excuse becomes a GitHub issue without approval. Other people can see it and git cannot revert it, so each issue from a comment audit has the `comment-audit` label, and reverting the audit decision closes the issue.
- `auto` works only with `diff`. A whole repo or folder still needs the user's approval, because one run there can delete hundreds of items.
- A comment diff audit with `auto` commits its edits. Without `auto`, it still leaves them uncommitted.
- The fix runs keep ADR 0010's rules: another run starts only for a serious issue that a fix added or for a first failed fix, and the cap stays at three.
- Nothing reviews the audits' edits after they are made. The second check, the tests and the user's reverts are the guards.
- A test that already fails before the test audit goes to the user. Without `auto`, the audit fixes the product bug behind it; with `auto`, no review would read that fix.
- A revert commit carries a `Reverts-audit-decision:` trailer, so the branch itself tells a later audit which items to leave alone. The run folders in `/tmp` do not last long enough for that.
