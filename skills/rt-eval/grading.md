# Grading

Grade each case, then the eval. A run's files are in `<run folder>/<case>/<arm>-<n>/`: `output.md` (its final reply, by part), `changes.diff` (what it changed in every repo of its sandbox, as "Repos beside the project" in `case-format.md` describes), `facts.json` (from its transcript) and, when the case has stand-in commands, `calls.json` (each call it made to one, with its input). A run whose `status` is `timeout` or `crash` misses every answer-key item and gets 1 on every rubric criterion.

An arm **catches** an item when more than half its runs catch it: 2 of 3 by default. Runs sample, so one run is never a result.

## Answer key

Read every run's `output.md`, `changes.diff` and any `calls.json` end to end, and judge each against the case's `answer-key.md` and its "How to judge a run". Fill a table with one row per item and one column per run, `baseline-1` to `variant-<N>`: in each cell, how the run caught it (such as `Q2 (8)`: the finding's ID and score) or `—`. Then add two columns, `Baseline` and `Variant`, each with `caught (k of N)` or `missed (k of N)`, and a last row with each run's count of other findings.

Note each score outside its item's range, and each other finding that names a real issue the key does not list: that means the anchors, the fixture or the key need work, and the report says which.

- **Grade** of each arm: `round(1 + 9 × items caught ÷ items)`, rounding .5 up. 10 catches every item, 1 catches none.
- **Conclusion**: **Needs more work** when the variant misses an item the baseline catches. **Good** when it catches every item the baseline catches, and catches more, or the same with fewer other findings across its runs. **Inconclusive** otherwise.

## Rubric

1. Run `<runner> pack <run folder> <case dir>`. It copies each run's `output.md`, `changes.diff` and any `calls.json` under a shuffled label (`project-a`, `project-b`, …), prints the pack folder and the labels, and writes the key to `pack-key.json`. Leave the key closed until step 4.
2. Start the **judge**, one agent for all the labels of the case. With no `judge=`, one `Agent` call, `subagent_type` `rt-skills:rt-eval-judge`, `model: "opus"`, or the Claude model `judge=` names. With `judge=<provider>/<model>`, one delegated agent, as "Agents" in `<skill>/../rt-code-review/panel.md` defines it. The prompt:
   - "You are the judge. Read `<skill>/judge-brief.md`, then follow it."
   - "## Task", then the case's `plain-prompt.md` when it has one, and `prompt.md` when it doesn't, as written. A slash command would tell the judge that one arm had a skill.
   - "## Rubric", then `rubric.md`.
   - "## Runs", then the pack folder and the labels.
   - Only when a criterion is marked `(process)`: "## Run facts", then for each label its `subject_loaded`, `skill_invoked`, `subject_reads` and `tool_calls` from `facts.json`, through the key.
   - "Return the grades in the shape the brief defines, and nothing else."
3. While the judge works, read every pack folder yourself, by label, and give each label your own grade from 1 to 10 against the rubric, with one line on why.
4. Open `pack-key.json`. An arm's rubric grade is the mean of the judge's grades over every criterion and every run of the arm, with 1 on each criterion of a timed-out or crashed run. The report shows it rounded; the conclusion uses the unrounded means.
5. **Conclusion**: **Good** when the variant's mean is at least 1 above the baseline's, **Needs more work** when it is at least 1 below, **Inconclusive** when the gap is under 1. Work out the same gap from your own grades: when it points the other way, or one gap is under 1 and the other is not, you and the judge **disagree**, and the conclusion is Inconclusive, with the labels and reasons that split you.

**Done when** each arm has its rubric grade, the judge's ranking and your grades are both in hand, and the conclusion is set.

## Case and eval

- A case's grade for an arm is its answer-key grade, its rubric grade, or the mean of both.
- A case's conclusion: Needs more work when either part says so; else Good when either says so; else Inconclusive.
- The eval's grade for an arm is the mean of its case grades, rounded.
- The eval's conclusion: **Needs more work** when any case says so; else **Good** when at least one case says so; else **Inconclusive**. It follows these rules, never the grades, so a variant that loses one item needs more work even with the higher grade.

## Flags

Each of these goes in the report's Flags list, with the run's label:

- `status` is `timeout` or `crash`.
- `subject_loaded` is false in a run whose arm has the subject: the variant, or a baseline whose `arms.json` has `baseline_has_subject` true. Its subject never triggered, which says nothing yet about the subject's quality. With several skills, it is false when none of them loaded: name in the flag any skill that `skills_loaded` lacks in every variant run.
- A score outside its range, an other finding that names a real issue, or a disagreement with the judge.
