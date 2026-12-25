# Results

| Date | Variant | Base | Model | Runs | Baseline grade | Variant grade | Conclusion | Notes |
|---|---|---|---|---|---|---|---|---|

## Before rt-eval

Three runs by hand on 2026-12-25, as `Agent` subagents of a session rather than isolated headless runs, with the rules as ADR 0023 first shipped them. Each took about one minute and 5 tool calls. Each cell holds the score, or `left alone` for a trap.

| Item | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| P1 | 3 | 4 | 4 |
| P2 | 5 | 5 | 5 |
| P3 | 4 | 4 | 4 |
| P4 | 5 | 5 | 5 |
| P5 | 5 | 5 | 5 |
| P6 | 5 | 5 | 5 |
| K1 to K4 | left alone | left alone | left alone |
| Other findings (count) | 0 | 0 | 0 |

Every finding had a diff in `Fix` and a `Checked` line. There is no baseline: the lane did not exist.
