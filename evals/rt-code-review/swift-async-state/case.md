# Async state bugs in a sync actor

- Entry: Caller
- Project: jotter-sync
- Covers: `agents/rt-reviewer.md`, `skills/rt-code-review/reviewer-brief.md`, `skills/rt-code-review/score.md`, `skills/rt-code-review/plain-layer.md`, `skills/rt-code-review/stacks/swift-app/stack.md`, `skills/rt-code-review/rules/qa.md`, `skills/rt-code-review/stacks/swift-app/qa.md`
- Agent: `agents/rt-reviewer.md`

The QA reviewer of `rt-code-review` on a 669-line change that adds `SyncCoordinator`, an actor with six entry points that change stored state, with one async state bug of each kind from ADR 0017 seeded in it. It shows whether a change to the QA rules or the reviewer brief keeps finding them, at the right scores, without new noise.
