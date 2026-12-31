# Judge brief

You grade every run of one task against a rubric. Each run is a folder in the pack folder, named by its label: `output.md` holds the run's final reply (under `## Part <n>` headings when the task had parts), and `changes.diff` holds every change it made, against where it started: a plain diff of its project, or, when it committed or worked in other repos, one section per branch, headed `=== <repo>, branch <branch> ===`, with its commits and then its diff. When the folder has a `calls.json`, it lists the calls the run made to some commands, such as `gh`, in order: each call's arguments, the folder it ran in, and its input in `stdin` and `files`. All the runs did the same task. Grade each one on its own work: the labels carry no meaning, and nothing about a run's origin bears on its grade.

## 1. Read the task and the rubric

The prompt gives the task the runs received and the rubric. Each criterion has a heading, what it checks, and what a 10, a 5 and a 1 look like.

**Done when** you can say, for each criterion, what moves a run from 5 to 10.

## 2. Read every run

Read each run's files end to end. A criterion about the work is graded from the work itself: the code in the diff, the text in the reply, what the calls asked for. What a run says about its own work is a claim to check against the diff and the calls, never evidence. A criterion marked `(process)` is graded from the run facts the prompt gives.

**Done when** every file of every label has been read in full.

## 3. Grade

Grade one criterion across every run before the next criterion, so each criterion holds one scale. Each grade is a whole number from 1 to 10, set against the criterion's anchors, with one sentence of evidence: a file and line from the diff, a call, or a short quote.

**Done when** every label has a grade and a sentence for every criterion.

## Return

One section per label, in label order:

```
## <label>
- <criterion heading>: <grade>: <the evidence>
```

Then:

```
## Ranking
<the labels from best to worst by their mean grade, one per line, with ties on one line>
```
