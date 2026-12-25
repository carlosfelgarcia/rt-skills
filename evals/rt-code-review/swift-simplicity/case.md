# Needless complexity in a hiking log

- Entry: Caller
- Project: trail-log
- Covers: `agents/rt-reviewer.md`, `skills/rt-code-review/reviewer-brief.md`, `skills/rt-code-review/score.md`, `skills/rt-code-review/plain-layer.md`, `skills/rt-code-review/stacks/swift-app/stack.md`, `skills/rt-code-review/rules/simplicity.md`, `skills/rt-code-review/stacks/swift-app/simplicity.md`
- Agent: `agents/rt-reviewer.md`

The Simplicity reviewer of `rt-code-review` on a 434-line change that adds a hiking log to a small package. The change works. It holds one needless complexity of each kind from ADR 0023, and four **traps**: code that looks too complex but has a reason, which only a reader who checks the ADR, the tests, the README or the behavior finds. It shows whether a change to the simplicity rules or the reviewer brief keeps finding the first and leaving the second alone.
