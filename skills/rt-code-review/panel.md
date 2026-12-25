# Panel

A **panel** is one review by two **panelists** of different model families: the **lead**, always Opus, and the other panelist. Each panelist runs the lane reviewers, each finding goes to a verifier on the panelist that did not find it, and the lead rules on each **dispute** of its own findings (ADR 0015). The panel replaces steps 2 and 3 of [`SKILL.md`](SKILL.md) and adds to its steps 4 and 5. Start each step only when the one before is done.

## Agents

Every agent gets the prompt that `SKILL.md` gives its role. The panelist decides the route:

- **Lead agent**: one `Agent` call, with the `subagent_type` that `SKILL.md` names and `model: "opus"`.
- **Delegated agent**: one `delegate_task` call, with `mode: "async"`, `role: "review"`, the other panelist's `providerInstanceId` and `model` as `target`, and its effort option (`reasoning_effort`, `reasoning`, `effort` or `thought_level`, as `orchestrator_capabilities` lists it) at `high` in `target.options`. Its `task` is "You are a read-only agent: you read files and run read-only git commands, and the checkout stays as you found it." and then the prompt. Its result is the task's `summary`.

Start agents in waves, as step 3 of `SKILL.md` defines, with lead and delegated agents in the same waves. Call `t3_background_wait` with the wave's task IDs, and read each task with `task_status` when its completion arrives. A delegated agent that ends in an error, or with no summary, has failed.

**Guard.** Before the first wave, record `git status --porcelain` and `git rev-parse HEAD`. Run both again after each wave. When either differs, stop and say: "A panel agent changed the checkout, so the panel stopped." Show `git status --short`.

## 1. Resolve the panelists

`panel=<provider>/<model>` names the other panelist; a plain `panel` means `cursor/grok-4.7`. Load `delegate_task`, `task_status`, `t3_background_wait` and `orchestrator_capabilities` with `ToolSearch`, then call `orchestrator_capabilities`, with `search: "<model>"` when the model is not in its list. Stop with one sentence when:

- a tool does not load: a panel needs T3 Code's `delegate_task`;
- the provider is `claudeAgent` or the model starts with `claude`: the panelists must be of different families;
- the provider or the model is not listed, its provider has a constraint, or its `canRunChildTask` is false.

The panelists' names are `Opus` and the other panelist's model, such as `grok-4.7`.

**Done when** both panelists have names and the other panelist's provider, model and effort option are known.

## 2. Review

The Architecture, Test and Simplicity reviewers and the QA reviewers (one per QA shard, as step 2 of `SKILL.md` says) as lead agents, the same reviewers as delegated agents, and the change summariser as a lead agent. Make the coverage report once, as step 2 of `SKILL.md` says, and start both panelists' Test reviewers after it with the same `Coverage:` line. When a delegated reviewer other than a follow-up fails, stop and say: "The <model> <lane> reviewer failed, so the panel stopped." Half a panel looks like a whole one in the report.

Check each panelist's await tables on their own, as step 2 of `SKILL.md` says. A follow-up QA reviewer runs on the panelist that missed the functions, and its findings are that panelist's.

**Done when** every agent has returned, and, for each panelist, every `async` function that step 2 of `SKILL.md` checks has an await table or is missing.

## 3. Merge

Match the findings of both panelists' reviewers:

- **Same claim at the same place**: two findings in one file, with `Where` lines at most 5 lines apart, that describe the same problem. They become one finding, with the lead's block and `Found by: both`, in the lead's lane.
- **Partial overlap**: two findings at the same place that make different claims, in the same lane or not, such as a missing test and the bug it would catch. They stay two findings, and each names the other in `Related`.
- Every other finding keeps `Found by: <its panelist>`.

When you are unsure whether two claims are the same, keep them apart and relate them.

Give each finding its finding ID as step 3 of `SKILL.md` says. Within a lane, number the `both` findings first, then the lead's, then the other panelist's, each in the order step 3 of `SKILL.md` gives.

**Done when** every reviewer's finding is in exactly one merged finding, and each merged finding has an ID, a `Found by` and its `Related` IDs.

## 4. Cross-verify

Start one verifier per finding, with the prompt of step 3 of `SKILL.md`. It runs on the panelist that did not find it:

| Found by | Verifier | Verified by |
|---|---|---|
| Opus | delegated agent | the other panelist |
| the other panelist | lead agent | Opus |
| both | delegated agent | the other panelist |

Put the lead verifiers in the first waves. Start a refused verifier once more, and make a finding Unverified, as step 3 says. Then run the host probes of the Unproven findings, as step 3 says.

**Done when** every finding has a verdict, is Unverified, or has a probe result.

## 5. Rule on disputes

A **dispute** is a verdict from the other panelist, on a finding that Opus found alone or with it, that is Refuted, Not worth fixing, or Regraded into a band other than the reviewer's score. A verdict that a host probe settled is not a dispute. When Opus verified the finding, its verdict is final.

Start one lead agent per dispute, in waves, with `subagent_type` `rt-skills:rt-verifier`. Prompt: the target block; "You are the lead of a panel. Read `<skill>/verifier-brief.md`, `<skill>/score.md`, `<skill>/plain-layer.md` and `<skill>/stacks/<stack>/stack.md`, then follow them. A verifier on the other panelist disputes this finding, and its verdict comes after the finding. Trace the code yourself. Your verdict is the ruling, and it is final."; the finding's block; "Disputed verdict:" and the verdict's block; "Return your verdict in the shape the brief defines, and nothing else."

The **ruling** replaces the disputed verdict as the finding's status. When it is Unproven, run its host probe as step 3 says. Start a refused lead agent once more, as step 3 says. A lead agent that failed or was refused twice, or a ruling with a line missing that its verdict needs, makes the finding Unverified.

**Done when** every dispute has a ruling, or its finding is Unverified.

## Render and reply

Continue with step 4 of `SKILL.md`, and add:

- to `meta.md`: `- Panel: Opus, <other panelist>`;
- to `qa-tables.md`: a `# <panelist>` heading before each panelist's sections;
- to `findings.md`, per ID after its other blocks: `=== <ID> panel`, with `- **Found by:** <Opus | other panelist | both>`, `- **Verified by:** <panelist>` and, when it has any, `- **Related:** <IDs>`; and `=== <ID> ruling` with the ruling's block, when the lead ruled. A finding's `=== <ID> probe` belongs to its ruling when it has one.

In step 5, the reply gets this line after the table: `Found by: Opus <n> · <other panelist> <n> · both <n>`. Count the findings that are not dismissed, from the status lines `render.py` prints. The `Await tables missing` line names the panelist before each list: `Opus: <functions> · <other panelist>: <functions>`.
