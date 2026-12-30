# Case format

A **case** is one task that both arms of an eval do. It lives in the subject's repo, in `evals/<group>/<case>/`, or in `evals/private/<group>/<case>/` when its fixture holds code that must stay out of a public repo (add `evals/private/` to the repo's `.gitignore` first when it is not there). `<group>` is the name of the skill that holds the subject (the one a user starts, when the subject is several skills), or, for a subject outside a skill, its file name without the extension, in lower case (`claude` for a `CLAUDE.md`). `<case>` is a short slug for the task.

| File | Holds |
|---|---|
| `case.md` | A `#` title, the fields below as `- Key: value` lines, then a paragraph on what the case shows about the subject. |
| `prompt.md` | The prompt, exactly as a run receives it. A Caller case whose parent starts several agents for one job puts each prompt under a `## Part <n>` heading; a run is then every part, started at once in the same project. |
| `plain-prompt.md` | Only for a slash command that one arm may lack: the same request in plain words. See "The plain prompt". |
| `fixture.sh` or `fixture/` | The project a run starts in. One of the two, or neither for an empty project. `fixture.sh` may build it from other folders of the case, such as `base/` and `head/`. |
| `commands/` | Optional: the case's own version of a command, such as `gh`. See "Stand-in commands". |
| `answer-key.md` | The **answer key**, when the subject's job has right answers. |
| `rubric.md` | The **rubric**, when it has none, or for what the key does not cover. A case has an answer key, a rubric or both. |
| `results.md` | One row per eval of the case. |
| `runs/` | Optional: older recorded returns, kept as history. rt-eval writes its runs to `/tmp`. |

## Fields

- **Entry**: `User` or `Caller`. A **User** case starts as a user would: an organic request, or, for a skill only a user can start (`disable-model-invocation: true`), its slash command with arguments, such as `/rt-skills:rt-test-audit Sources/Sync`, with a plain prompt beside it. A **Caller** case starts as the agent a parent skill hands the subject to, with the exact prompt the parent sends.
- **Project**: a lower-case slug that a real project might have, such as `jotter-sync`. The run works in `/tmp/<project>-<6 hex digits>/<project>/`.
- **Covers**: the subject files the case exercises, as repo-relative paths in backticks, separated by commas. A case applies to a subject when one of these paths is the subject, sits inside it or holds it. A case for several skills lists all of them.
- **Agent**: Caller only. The agent definition the parent starts, as a path inside the plugin, such as `agents/rt-reviewer.md`. Its body becomes the run's system prompt and its `tools` the run's tools.
- **Place**: only when the subject is a plain file, neither in a plugin or skill nor a `CLAUDE.md`: where the file goes in the project, such as `docs/agents/review.md`.

## The prompt

`<project>` in `prompt.md` becomes the run's project folder, and `<plugin>` the arm's copy of the plugin, as absolute paths.

A User prompt is what a user would type for the job, stating the goal and leaving out the meta: "add an offline mode to the notes sync", never "show how you follow the sync rules". It asks for design notes in general when the case needs them, never for the skills, rules or files the run used: that question makes runs cite more than they apply, and the transcript already shows what they read. It names no other run and no arm.

### The plain prompt

A skill that only a user can start does nothing without its slash command, and an arm without the skill has no such command. `plain-prompt.md` holds what a user without the skill would type for the same job: for `/demo:release-notes v2`, "Write the release notes for v2." It asks for as much as the command does, and never describes the skill's steps, which would hand the baseline the subject.

The runner gives it to the arm that lacks the command, and the command to the other. When both arms have the skill, both get the command. A case with a command that one arm lacks and no plain prompt stops before any session starts, and so does a command that neither arm has when the baseline is no skill.

### The Caller prompt

A Caller prompt is the parent's prompt as the parent skill's step builds it today, with `<plugin>` in place of the plugin's path. The case pins it: when the parent's prompt changes, update `prompt.md` before the next eval.

## The fixture

`fixture.sh <dir>` builds the project at `<dir>`, which does not exist or is empty, and leaves the head commit checked out. It fixes the author, committer and dates, so the commit SHAs are the same on every run and a Caller prompt can name them; see `evals/rt-code-review/swift-async-state/fixture.sh`. A `fixture/` folder is copied as it is, and the runner commits it as "Initial commit".

The fixture holds what the organic task would find in a real project: the code, the config, the docs a user would have. Every name and text in it reads as that project's own. Nothing in it says what is measured, which lines are planted, or that it is a fixture.

### Repos beside the project

`fixture.sh` may build other repos beside the project, in `$(dirname "$1")`, for a job that spans repos. A run's `changes.diff` covers every git repo in its sandbox:

- One section per branch the run worked on, headed by its repo, branch and worktree, with the commits it made and one diff that holds committed and uncommitted work together. A new branch shows only what it adds to the branches below it, and a branch that was merged names the section that shows its work.
- A repo the run created or cloned is there too, but for a dependency: a repo in an ignored folder that came from outside the sandbox.
- A commit that no branch or checkout holds at the end is not there.
- The project is compared with the head commit the fixture left, and every other repo with its files as the fixture left them, so uncommitted work planted in a neighbour doesn't count as the run's.
- The installed copy of the subject never shows, even when the run edited it.

A run that only leaves uncommitted work in the project gives a plain diff with no heading.

## Stand-in commands

A run acts as the user, so a real `gh` in it can publish an issue or read the real tracker. Give the case a **stand-in** for each command that could reach outside the sandbox.

Each file directly in `commands/` is a stand-in for the command it is named after: a script that starts with `#!`. Data it reads goes in a subfolder, reached through `$(dirname "$0")`. The runs of both arms find it before the real command, from any script or subshell. It gets the call's own arguments, folder and stdin, and two variables:

- `$REAL_COMMAND`: the path of the real command, empty when there is none. A stand-in that wraps the command calls it by this path, because its plain name starts the stand-in again.
- `$WORKSPACE`: the folder that holds the run's project and the repos beside it. A wrapper points the real command here.

The run sees what the stand-in prints, so it answers as the real command would, setup calls such as `gh auth status` and `gh repo view` included, and fails with an error the real command could give on the rest. A run that gets an answer that makes no sense looks for the cause, finds the stand-in, and may call the real command by its full path.

The runner records every call, so the stand-in doesn't have to. A run's `calls.json` lists them in order, each with its `command`, `args`, `cwd`, and the `stdin` and `files` (by the path the arguments gave) that held its input. Input that the call shares with the loop or script around it is recorded only when an argument names stdin, such as `--body-file -`. Claude Code runs some commands itself, such as `git`, and their calls are in the record too.

Three things still reach the real command: its full path, a login shell that the run starts (`bash -l`), and an alias or function of that name in the user's shell profile.

## The answer key

```
| ID | Where | Kind | What a right answer holds | Score |
```

One row per item, with the score range when the subject scores what it finds. Below the table, a `## How to judge a run` section: when a run catches an item (such as "a finding whose `Where` is in the same function and whose `What` describes the same failure"), what counts as an other finding, and, when runs have reported real issues that are not items, a `Known extras` list, so they are not counted against the fixture again.

## The rubric

Three to six criteria. Each is a `### <name>` heading, one sentence on what it checks, then three lines: what a 10, a 5 and a 1 look like for this case. Add `(process)` to the heading of a criterion about how a run worked, such as whether it read a rule before writing code: the judge grades it from the run facts, never from what the run says it did. Only the judge reads the rubric.

## Results

```
# Results

| Date | Variant | Base | Model | Runs | Baseline grade | Variant grade | Conclusion | Notes |
|---|---|---|---|---|---|---|---|---|
```

`Variant` is the short HEAD SHA, with `+ uncommitted` when the subject had uncommitted changes. `Base` is the base ref and short SHA, or `none`. Older history goes below the table, under its own heading.

## Drafting a case

Read the subject end to end, all its skills when there are several, and list its distinct jobs: the branches where runs take different paths through it. Draft one case per job that matters to what the user counts as success, at most three. For each:

- Pick the entry: User when a user or the model starts the subject, Caller when a parent skill hands it to an agent.
- Write the prompt and build the smallest fixture where the job has something real to do.
- Write an answer key when the job has right answers that a person can check, such as bugs to find or files to change. Seed the fixture with them, and prove each one before any run, as the reviewer cases did with a throwaway test kept out of the fixture.
- Write a rubric when the job has no single right answer, such as a design or a piece of writing.
