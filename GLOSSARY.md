# RT Skills

Agent skills for RationalBit Swift apps and OD Studios pipeline packages, packaged as an installable Claude Code plugin.

## Language

**Architecture reviewer**:
The code reviewer that judges how a change is structured.
_Avoid_: design reviewer, standards reviewer

**Test reviewer**:
The code reviewer that judges a change's tests, and the new behavior that has none.
_Avoid_: coverage reviewer

**QA reviewer**:
The code reviewer that judges whether the production code in a change works.
_Avoid_: Q&A reviewer, quality reviewer

**Simplicity reviewer**:
The code reviewer that finds production code in a change that can be made simpler.
_Avoid_: cleanup reviewer, refactoring reviewer

**Simpler**:
Leaving a reader fewer things to keep in mind, with the same behavior for every caller. Fewer lines alone do not make code simpler.
_Avoid_: shorter, cleaner, more elegant

**QA shard**:
The part of a large change's production files that one QA reviewer judges, with the files of one type kept together. A re-review, or a change at or below the shard size, has one QA reviewer and no shards.
_Avoid_: batch, group, slice

**Await table**:
What the QA reviewer returns for each changed async function that writes stored state: one row per `await`, naming the entry points that can run while the function is suspended and what each reads, and where each failure branch leaves each field and which later call recovers it.
_Avoid_: trace table, state table

**Coverage report**:
What the main session gives the Test reviewer of a first review: for each production file, the added lines that no test ran and the added lines that ran in part (the line ran, a part of it did not, such as a `guard`'s `else`), from one test pass with coverage. It holds facts and judges nothing.
_Avoid_: diff coverage, untested lines, coverage check

**Target**:
The change a code review judges or a walkthrough explains.
_Avoid_: review target, scope, input

**Change summary**:
An overview of the target, its reversibility when its stack is known, a change entry for each behavior change, and a list of the other changes. It opens a code review report and is the whole of a walkthrough. It judges no code.
_Avoid_: description, changelog

**Change entry**:
One behavior change that the target makes, in the change summary: how it worked at BASE, how it works at the head, and why it changed. Small mechanical edits get no change entry.
_Avoid_: bug, lesson, item

**Plain layer**:
The part of a change entry or finding that a reader who knows the app, but not its code, reads first: its title, why it matters and its scenario. It cites no file; the technical part under it holds the code and the citations.
_Avoid_: summary, non-technical version, TL;DR

**Scenario**:
A short story that shows one change entry or one finding through the steps a person takes, in words for someone who knows the app but not its code. For a change entry it tells what happened at BASE and what happens at the head; for a finding, how the issue goes wrong and what happens once it is fixed. A change that no user sees gets a scenario about the next developer or the calling code. It cites no file, and gives each technical term a short description.
_Avoid_: example, story, use case, repro

**Stack**:
The kind of codebase a target belongs to, such as a Swift app or a pipeline package. It picks the rule sets the reviewers apply.
_Avoid_: language, platform, profile

**Change summariser**:
The agent that writes the change summary: in a code review while the reviewers work, and alone in a walkthrough.
_Avoid_: fourth reviewer, summary reviewer

**Walkthrough**:
A change summary of a change on its own, to understand it: no reviewers, no verifiers and no findings. The stack is optional.
_Avoid_: read-only review, light review, explanation

**Reversibility**:
How far a `git revert` of the whole target takes the world back: **Revert-safe** (it restores everything), **Revert with cleanup** (something the change wrote stays behind in the new shape and needs a step to clean up) or **One-way** (a revert cannot undo part of it). Each stack file lists its triggers.
_Avoid_: risk, blast radius, severity of the change

**Verifier**:
The agent that checks one finding, whatever its score, and gives it a verdict. In a panel, it runs on the panelist that did not find the finding.
_Avoid_: checker, validator, second reviewer

**Verdict**:
A verifier's judgement of one finding: **Confirmed** (the issue exists and its score is right; **Proven** when the evidence shows it, **Not proven** when the verifier could not prove it either way), **Regraded** (the issue exists at a different score; Proven or Not proven, as for Confirmed), **Not worth fixing** (the issue exists, but the repo endorses it, the tooling reports it, the fix costs more than it saves, or it is in code the change does not touch or worsen) **Refuted** (the issue does not exist) or **Unproven** (the claim rests on runtime behaviour the code does not show, so it goes to a host probe).
_Avoid_: result, outcome

**Dismissed finding**:
A finding whose verdict, or ruling, is Not worth fixing or Refuted, a re-review finding whose origin is Before the fix run, or a bot finding that repeats a dismissed, skipped, held or open finding from an earlier review. The report keeps a dismissed finding that has a verdict, collapsed, with the verifier's reason.
_Avoid_: rejected finding, false positive

**Unverified finding**:
A finding whose verifier ran and failed, returned a block in the wrong shape, or was refused at start twice. The report keeps it as the reviewer wrote it, with an `unverified` tag.
_Avoid_: unchecked finding

**Host probe**:
The smallest script that shows how a host, library or tool behaves at runtime, written by a verifier for an Unproven finding and run by the main session within the stack file's limits. Its output settles the finding.
_Avoid_: test, repro, experiment

**Finding ID**:
The lane letter and number that names one finding within one report, such as `Q2`, or `B` and a number for a bot finding. It is given when the findings are collected, before verification, and never changes.
_Avoid_: finding number, key

**Findings file**:
The record a code review leaves next to its report: the target and every finding with its ID, verdict and fix. It is what a later step reads, because the report is written for people.
_Avoid_: findings export, report data

**Bot finding**:
A finding that a GitHub bot raised and the user passes in by hand. It has no verdict until a verifier gives it one.
_Avoid_: bot comment, external finding

**Manual check**:
Something a bot asks for that only a person can do, such as a device test or a deployment. It is not a finding, so it gets no verdict.
_Avoid_: to-do, follow-up

**Fix context**:
The record of each finding that fix runs on a branch handled: how it was fixed, or why it was not. A re-review's reviewers receive the rows of its own fix run; verifiers never receive it.
_Avoid_: fix notes, review hints

**Fix run**:
One pass of fixing a single set of findings: the findings of one report, or one set of bot findings. It ends with one re-review at most.
_Avoid_: fix pass, fix loop

**Re-review**:
The one code review at the end of a fix run, with a fix context. It judges only the commits of that fix run: it reports a fix that does not solve its finding, and an issue that a fix added: a Blocking issue in any lane, or a bug on a rare path in the QA lane. It does not look for issues that existed before the fixes, or for smaller issues in the fixes' code.
_Avoid_: second review, follow-up review

**Held finding**:
A finding at or above the threshold that a fix run leaves for the user: Confirmed or Regraded but Not proven, Unproven, Unverified, one whose fix needs more than the finding describes, an open finding that a bot run did not handle, a finding whose origin is not settled, or a Failed fix whose finding a fix run already tried again. Unlike a dismissed finding, it may still be real.
_Avoid_: deferred finding

**Origin**:
Where a re-review finding comes from, proposed by its reviewer and settled by its verifier: **Added by a fix** (the issue does not exist before the fix run's first commit), **Failed fix** (it is a fixed finding that its fix did not solve) or **Before the fix run** (the issue exists before the fix run, and no fix of the run was meant to solve it), which a re-review does not judge, so the finding is dismissed. When the verifier cannot tell, the origin is not settled. Only re-review findings have an origin.
_Avoid_: regression, cause, source

**Skipped finding**:
A finding that a fix run leaves unfixed because its score is below the threshold, or, for a finding that a fix added, below the Blocking band (below 7 in the QA lane). It may be real, but it is not worth a commit at this threshold. The fix context records it.
_Avoid_: ignored finding, held finding

**Threshold**:
The lowest score a fix run fixes, from 1 to 10. When the user sets none, it is 3 for the Simplicity reviewer's findings and 4 for all others.
_Avoid_: cutoff, minimum severity

**Open finding**:
A finding a review reported and did not dismiss, which no fix run has handled yet.
_Avoid_: pending finding, unfixed finding

### Score

**Score**:
A number from 1 to 10 for the harm a finding causes if nobody fixes it, set against the anchors in the review skill's `score.md`. The reviewer proposes it and the verifier's verdict settles it. It sets the finding's band, and a fix run compares it with the threshold.
_Avoid_: priority, rating, severity score

**Band**:
The name for a range of scores: Blocking, Should-fix or Nit. Reports count findings by band.
_Avoid_: severity, level

**Blocking**:
The band for scores 8 to 10: a finding that causes a bug, data loss, a security hole or a broken caller, or a test that cannot fail for the defect it exists to catch.
_Avoid_: critical, must-fix

**Should-fix**:
The band for scores 4 to 7: a finding that works today but costs time later, such as a design smell, untested new behavior or an unclear failure mode.
_Avoid_: major, warning

**Nit**:
The band for scores 1 to 3: a finding about taste, a small local simplification, or a wrong comment or name with no effect on behavior.
_Avoid_: minor, suggestion

### Panel

**Panel**:
A code review by two panelists of different model families. Each panelist reviews the target, and each finding goes to a verifier on the other panelist.
_Avoid_: debate, cross-review, dual review

**Panelist**:
One of the two models of a panel. One of them is always the lead.
_Avoid_: model A, model B, judge

**Lead**:
The Claude panelist of a panel, always Opus. It rules on disputes of its own findings.
_Avoid_: chief, leader

**Dispute**:
A verdict from the other panelist that makes a finding of the lead Refuted or Not worth fixing, or regrades it into a different band.
_Avoid_: disagreement, conflict

**Ruling**:
The lead's final verdict on a dispute, in the shape of a verdict. It replaces the disputed verdict as the finding's status.
_Avoid_: final verdict, tiebreak

### Test audit

**Test audit**:
A deliberate pass over existing tests that removes or repairs the ones that cannot catch a defect or repeat proof another test already gives, with the production code only they use. It judges the existing tests under a path, or, as a diff audit, the tests the current branch adds or changes.
_Avoid_: test cleanup, test review, pruning

**Campaign**:
A test audit of a whole subsystem in one branch, batch by batch, ending with a check that no contract lost its only proof.
_Avoid_: sweep, big audit

**Batch**:
The tests of one production owner, which a test audit judges and edits together, in one commit.
_Avoid_: lane, slice, group

**Contract**:
One behavior that callers of the code rely on and can observe, such as a result, a stored record, a message sent or an order of events.
_Avoid_: feature, case, requirement

**Owner**:
The production code that a contract belongs to, and the strongest place a test can prove it.
_Avoid_: module, unit, subject

**Keeper**:
The one test or suite that proves a contract after a test audit; other tests of the same contract are merged into it or deleted.
_Avoid_: canonical test, survivor

**Ledger**:
The written record of a campaign batch: every test in it with its mark (Retain, Fix, Consolidate or Delete) and the evidence for the mark.
_Avoid_: inventory, audit log

**Test-only seam**:
Production code that only tests call, such as an export, a reset hook, a flag or an injection parameter. A test audit deletes it along with the tests that needed it.
_Avoid_: test hook, backdoor

### Comment audit

**Comment audit**:
A pass over a repo's comments that deletes each one or moves what it says into the code, an ADR or an issue. It covers the comments the current branch changed, or every comment in the repo.
_Avoid_: comment cleanup, comment review

**Tautology**:
A comment that says only what the code beside it already shows.
_Avoid_: redundant comment, noise

**Excuse**:
A comment that justifies a hack instead of fixing it. A comment audit deletes it and files an issue to fix the hack.
_Avoid_: TODO, hack note

**Stale**:
A comment about code or behavior that no longer exists.
_Avoid_: outdated, obsolete

**Decision record**:
A comment that records an important, non-obvious decision about the code. It goes into an ADR when the decision is hard to reverse, surprising without context and the result of a real trade-off, and into the code's names, structure or tests otherwise.
_Avoid_: why comment, rationale

**Exception**:
A comment that a comment audit keeps because its meaning is below the ADR bar and no name, structure or test can carry it. Each report lists it.
_Avoid_: allowed comment, keeper

**Diff audit**:
A comment audit or test audit of what the current branch's changes add or sit inside, started with `diff`. A comment diff audit covers committed and uncommitted changes and leaves its edits uncommitted, for the user to commit with their work. A test diff audit covers committed changes only and commits each batch. With `auto`, as in a wrap-up, either one edits without asking and commits its audit decisions.
_Avoid_: branch audit, quick audit

**License header**:
The comment at the top of a file that states its copyright or license. A comment audit leaves it as it is. An Xcode template header is not one, even with its copyright line.
_Avoid_: copyright header, file header, legal notice

**Full audit**:
A comment audit of every comment in the repo, batch by batch, started with `codebase`. It commits each batch.
_Avoid_: campaign, sweep

### Wrap-up

**Chief of staff**:
The main session of a wrap-up. It starts one agent for each step, decides which step runs next and writes the report. It does not edit code while the steps run.
_Avoid_: lead, orchestrator, manager

**Wrap-up**:
The work on a branch between its code review and the user's last look: fix runs, then a comment audit, then a test audit, then one report of them all.
_Avoid_: post-review, follow-through, cleanup

**Audit decision**:
One change that a comment audit or a test audit made without asking the user, with its ID (`C` and a number for a comment, `D` and a number for a test), its reason, its original text and its commit. The user can have it reverted by its ID, and a later wrap-up of the same branch leaves a reverted one alone.
_Avoid_: decision, auto-fix, audit finding

**Second check**:
The read-only agent that looks at every change an audit plans, before the first edit, when no user approves them. What it disagrees with stays as it is and goes to the user.
_Avoid_: verifier, second reviewer, approval

**Decisions file**:
The record an audit leaves when it runs without asking: each audit decision, and each item it left alone, with its ID. The wrap-up's report and every revert read it.
_Avoid_: audit log, change log

**Suggested answer**:
The one choice a wrap-up would make for an item that needs the user, with one plain reason, written by whoever wrote the item's question. When the choice turns on something only the user knows, the item has no suggested answer and says what that is. The user accepts it or gives another answer; it is never applied on its own.
_Avoid_: recommendation, default, proposal

### Catch-up

**Catch-up**:
A short account of one piece of work the user left for a while: what it is, its standing, what is left and one next step. It changes nothing until the user agrees to that step.
_Avoid_: status report, summary, resume

**Standing**:
Where a piece of work is when a catch-up looks at it: **Done** (its PR is merged and nothing is left over), **Drop** (it is no longer needed: its PR was closed, the problem is gone from the base branch, or someone else's PR covers it) or **Continue** (it is still needed, or work is left that neither its PR nor the base branch holds). In doubt, it is Continue.
_Avoid_: verdict, conclusion, outcome, status

### Eval

**Eval**:
A comparison of two arms, the baseline and the variant, on the same cases, to learn whether a subject makes an agent do its job better. It never scores one subject on its own.
_Avoid_: test, benchmark, experiment, arena

**Subject**:
The instruction text that an eval judges: a skill, a rule or brief file, a section of a CLAUDE.md, or a prompt, in any repo. A process counts only when it is written as instructions an agent follows. Several skills that only work together are one subject.
_Avoid_: skill under test, target, prompt

**Baseline**:
The arm of an eval that runs without the change: the subject's current version, or no subject at all when the subject is new.
_Avoid_: control, before

**Variant**:
The arm of an eval that runs with the change: the new or edited subject.
_Avoid_: after, candidate, treatment

**Case**:
One task that both arms of an eval do: its prompt, its fixture (the files or repo it starts from), and its answer key, its rubric or both.
_Avoid_: scenario, test case, task

**Run**:
One arm doing one case once. Runs sample, so each arm does each case several times.
_Avoid_: candidate, trial, attempt

**Judge**:
The agent that grades every run of a rubric case, of both arms, in one pass and on one scale, seeing each run by a label only, never by its arm. It is a Claude model unless the user names another.
_Avoid_: grader, evaluator, scorer

**Entry**:
How a case's runs start: **User** (the prompt a user would type, or the slash command for a skill only a user can start) or **Caller** (the exact prompt a parent skill gives one of its agents, run as that agent).
_Avoid_: mode, trigger

**Plain prompt**:
The same request as a case's slash command, in the words of a user who doesn't have the skill. The arm without the skill gets it, and the judge sees it as the task.
_Avoid_: second prompt, baseline prompt, fallback prompt

**Stand-in**:
A case's own version of a command, such as `gh`, that a run finds before the real one, to keep the run from publishing anything or reading the real tracker.
_Avoid_: mock, stub, fake, shim

**Answer key**:
The known right answers of a case, such as the seeded bugs a reviewer should find, against which each run's output is checked.
_Avoid_: expected output, ground truth, oracle

**Rubric**:
Three to six concrete criteria for a case with no single right answer, that only the judge sees.
_Avoid_: scorecard, criteria list

**Grade**:
A number from 1 to 10 for how well one arm did its job in an eval, 10 the best, given to both arms in one pass so the two can be compared.
_Avoid_: score, rating, mark

**Conclusion**:
What an eval says about the variant: **Good** (it does better than the baseline and loses nothing), **Needs more work** (it loses something the baseline does), or **Inconclusive** (no difference shows, or the judge and the main session disagree). It follows the eval's rules, not the grades, so a variant that loses one answer-key item needs more work even with the higher grade.
_Avoid_: verdict, result, outcome
