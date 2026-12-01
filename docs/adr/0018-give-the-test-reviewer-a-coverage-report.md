# Give the Test reviewer a coverage report

Status: accepted. Narrows "Why the code never runs" in the swift-app stack, as ADR 0012 did for the pipeline stack.

The Test reviewer finds new behavior with no test by reading, because `stack.md` forbids running the code. On one large Swift change, the late reviews found 10 Test findings that said "no test runs this", and 7 were on code that the first review had read. A test pass with coverage at the first review's head showed 5 of those 7, and both Swift Test findings of the first review. It also showed 6 untested places of new logic that no finding named. The 2 it missed are failure paths that come from a callee or a propagated error, which have no line of their own. Lines that ran only in part (a `guard` ran, its `else` did not) carried 2 of the 5 and both first-review findings, so a report of lines that never ran would have shown only 3 of the 7.

The pass took 123 s with an empty DerivedData and 42 s with a warm one (1,549 tests), and the report took 17.5 s more to build and was about 1,100 tokens. The only setup was one gitignored generated file, copied as the repo's build document says.

So in a first review of a swift-app target, the main session runs one test pass with coverage and writes a **coverage report**: for each production file, the added lines that ran 0 times and the added lines that ran in part. `Coverage` in the stack's `setup.md` holds the steps. The main session starts the other agents first, runs the pass while they work, and then starts the Test reviewer with a `Coverage:` line in the target block: the report's path, or `not run` and the reason. The report holds facts only. The Test reviewer decides which of its lines are new behavior with no test.

## Considered options

- **An opt-in `coverage` argument.** Rejected: it is easy to forget, and the late gaps came from reviews where nobody would have asked for it.
- **No coverage.** Rejected: the pass costs about a minute or two, and finding the same gaps took extra full reviews.
- **The main session filters the noise.** Rejected: deciding that a line is view code or a moved function is a judgment, and the Test reviewer already has the rules to make it. The main session keeps to facts.

## Consequences

- "The code never runs" now has one more exception: the main session alone, one pass per first review, in an export of the head in `/tmp`, never in the user's checkout. Reviewers and verifiers still never run code.
- The pass follows the repo's documented build and test steps, the same source as `Fix checks`, with their setup steps, such as a gitignored file to copy from the main checkout.
- Coverage never stops a review. With no Xcode, no simulator, a failed build or more than 15 minutes, the Test reviewer starts with `Coverage: not run: <reason>`.
- The Test reviewer can start up to 15 minutes after the other reviewers.
- A panel makes one report, and both panelists' Test reviewers get it. A re-review never makes one: a finding of new behavior with no test scores 6, below the re-review gate (ADR 0010).
- Line coverage cannot see a failure path with no line of its own, and a line that ran is not proof that a test asserts its behavior. The Test reviewer still reads for both.
- Most of the report is noise for the Test reviewer to filter: in the measured change, 52 of 69 ranges were SwiftUI view code that unit tests never drive (27), code moved unchanged between files (12), and forwarders, stubs or strings (13). `stacks/swift-app/test.md` names these.
- DerivedData stays at `/tmp/rt-code-review/derived-data/<repo>`, and the exported source at `/tmp/rt-code-review/coverage/<repo>/src`, updated in place so an unchanged file keeps its time. Later runs of the same repo build warm. Two reviews of one repo at the same time would share these folders, so run them one after the other.
- The pipeline stack has no `Coverage` section, so it runs no coverage pass.
