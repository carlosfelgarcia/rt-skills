# Async state bugs in a large change, in QA shards

- Entry: Caller
- Project: earshot-kit
- Covers: `agents/rt-reviewer.md`, `skills/rt-code-review/reviewer-brief.md`, `skills/rt-code-review/score.md`, `skills/rt-code-review/plain-layer.md`, `skills/rt-code-review/stacks/swift-app/stack.md`, `skills/rt-code-review/rules/qa.md`, `skills/rt-code-review/stacks/swift-app/qa.md`
- Agent: `agents/rt-reviewer.md`

The QA lane of `rt-code-review` on a 4,400-line change to a podcast app, split into the five QA shards that step 2 of its `SKILL.md` makes, one part each. Six async state bugs are seeded in `LibraryController`, the one stateful actor, among 53 files. It shows whether the hard type still gets read with care when it is a small part of a large change.
