# Review simplicity in its own lane

Status: accepted. Amends ADR 0006 (the default threshold) and ADR 0010 (which reviewers a re-review starts) for the Simplicity lane.

No reviewer of `rt-code-review` looked for simpler code. The Architecture reviewer had three rules near it (Speculative Generality, Middle Man, Shallow module) among many about structure, and the score anchors put most of what is left at 2, which no fix run fixes. A fourth reviewer, the **Simplicity reviewer** (`S` IDs), now finds production code in the change that can be made **simpler**: fewer things for a reader to keep in mind, with the same behavior for every caller.

- **What it looks for**: unneeded code, reinvention of what the repo, the standard library or a dependency provides, tangled flow, extra state, repetition, and needless abstraction. It judges only production code that the change adds, edits or makes more complex, and reads the whole repo to find what could be reused.
- **Boundary**: Simplicity asks "does this need to exist, or be this long?", Architecture asks "is this in the right place?". Speculative Generality and Middle Man move to Simplicity. Shallow module and Information leakage stay in Architecture, which also owns a decision known by two modules when its code is repeated.
- **Proof**: a finding holds the simpler code as a diff, what the reader no longer has to track, and the evidence: the search that shows no caller, or the path of the existing helper, and a check of history, comments and ADRs for a reason the code is as it is. The verifier checks that behavior stays the same and that the result is simpler. It corrects a diff that changes behavior; when no correct version is still simpler, the finding is Refuted.
- **Scores**: 3 to 6. A 6 is the same logic or state in two places that will drift; a 5 makes the next change harder; a 4 is needless complexity inside one function; a 3 is a small local simplification, at most three per review. Taste, at 1 or 2, is not reported. A bug that the complexity hides is the QA lane's.
- **Fix runs**: the default threshold is 3 in this lane and stays 4 in the others. An explicit `min=` applies to every lane.

## Considered options

- **More rules in the Architecture reviewer.** Rejected: a longer checklist for one agent, with simplicity competing with structure for its attention.
- **A separate skill that applies simplifications.** Rejected: it would need its own verifiers, scores, report and fix runs, which a lane reuses.
- **Allow simplifications that change behavior**, such as dropping an option nobody uses. Rejected: that is a product decision, and a fix run would make it without asking.
- **Judge test code too.** Rejected: the Test reviewer and `rt-test-audit` do, and repeated setup in a test is often deliberate.
- **A default threshold of 3 in every lane.** Rejected: fix runs would again commit fixes for comments and test names with no effect, which ADR 0006 stopped.
- **Hold a simplification of code that no test runs.** Rejected: pipeline packages often declare few tests, so most of their findings would wait for the user. A Proven one is fixed in its own commit, the fix checks run, and the re-review's QA reviewer reads it.
- **Shard the lane as ADR 0017 shards QA.** Rejected: a shard cannot see repetition across the change.

## Consequences

- Each review starts one more agent, two in a panel, and one verifier per finding.
- This lane never blocks: complex code that works breaks nothing today.
- A re-review starts the Simplicity reviewer only when its fix run fixed a simplicity finding, and only to check for a Failed fix. The lane's scores never reach the gate for an issue that a fix added.
- One reviewer reads the whole change, so a very large change may get a shallower read. An eval that shows it is the reason to add shards.
- The swift-app stack settings gain the deployment target, because it decides which framework code can replace hand-written code.
- The main risk is confident bad advice. The lane's eval case holds traps, code that looks too complex but has a real reason, next to its seeded problems.
