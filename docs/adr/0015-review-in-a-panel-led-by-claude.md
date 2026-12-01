# Review in a panel led by Claude

Status: accepted. Changes ADR 0002 for panel runs: each finding still gets one verifier, but on the other panelist, and the lead can overrule it.

One review run samples the issues in a change; it does not list them all. On one large Swift change, two full `rt-code-review` runs at the same head, one on Grok 4.7 and one on Opus 5.5, returned 38 findings between them: only 3 were found by both, and verification dismissed only 3. The models disagreed by omission, not by contradiction. So `rt-code-review panel` runs one review with two **panelists** of different model families, Opus 5.5 and `cursor/grok-4.7` by default, and `panel=<provider>/<model>` replaces the non-Claude one. Each panelist runs the three lane reviewers, the main session merges their findings, and each finding goes to a verifier on the panelist that did not find it. Claude is always the **lead**: when the other panelist's verdict disputes a lead finding (Refuted, Not worth fixing, or a regrade into another band), a fresh lead agent rules on it, and its **ruling** is final.

## Considered options

- **Two models of the same family**, such as Opus and Sonnet through the `Agent` tool's aliases. Rejected: the value of the panel is two models that miss different things, and models of one family share more of their blind spots.
- **A debate on every finding.** Rejected: nearly every finding held in the run above, so a debate would mostly confirm findings. Cross-verification already makes each panelist weigh every finding of the other.
- **A rebuttal round and a Disputed status.** The author panelist answers a dispute once, and a finding that stays unresolved is held as Disputed. Rejected for a single lead: it adds a round, a status and a branch in `rt-fix-findings`, and a person still has to settle what it leaves open.
- **The main session rules on disputes.** Rejected: it has read every finding and verdict, which is the anchoring that ADR 0002 avoids. Each dispute gets its own lead agent.

## Consequences

- The lead rules only on disputes of its own findings. When Opus disputes a Grok finding, Opus has already judged it, so that verdict is final, and Grok's findings get no second view from Grok.
- A ruling keeps the proof rule: a Confirmed or Regraded ruling that is Not proven is held, as for any finding.
- Claude-side agents run with an explicit `opus` override, and the non-Claude panelist runs through the host's delegation tool (T3 Code's `delegate_task`). `SKILL.md`'s "no model override" does not hold for a panel. Without a delegation tool, or with a Claude model named as the other panelist, the panel stops.
- When a reviewer of the non-Claude panelist fails, the panel stops: half a panel would look like a whole one in the report. A failed verifier makes its finding Unverified, as today.
- A delegated agent has no tool restriction, so the main session compares `git status --porcelain` and HEAD before the panel and after each wave of agents, and stops when either changed. Delegated agents start in waves of at most 20, still one verifier per finding.
- A panel is only for finding issues. The re-review at the end of a fix run stays one model under ADR 0010, and a fix run whose source is a panel pins its re-review agents and verifiers to `opus`. Bot runs never use a panel.
