# Explain changes and findings in plain words, with a scenario

Status: accepted.

The report and the walkthrough were written for the person who reads the code. The overview named types and functions, every Before and Now sentence cited two or three `path:line`s, and a finding's `What` and `Why` described the code, not what a person sees. Someone who knows the app but not its code could not follow them. So each change entry and each finding now opens with a plain layer, for that reader, and keeps its technical part below it, collapsed. The plain layer of a change entry is its title, `Why` and a **scenario**: a short story of a person's steps, with what happened at BASE and what happens at the head. The plain layer of a finding is its title, `What`, `Why` and a scenario of how the issue goes wrong and what happens once it is fixed. The overview, the reversibility lines and a dismissed finding's `Reason` are plain too.

Plain text cites no file. Any term is allowed, a code name included, but a term that is too technical gets a short description at its first use in each entry or finding, because readers jump straight to one finding. The citations move to a "Where in the code" list in the technical part, so the summariser's claims stay checkable.

## Considered options

- **Replace the technical views with plain text.** Rejected: the developer still checks a change with the diagrams and code views, and `rt-fix-findings` needs the exact `Where`.
- **The verifier, or a separate writer agent, writes a finding's scenario.** Rejected: the reviewer has already traced the path that fails, and a concrete scenario sharpens the claim the verifier checks. A writer agent adds a step. The reviewer writes it, and the verifier rewrites it, as it does a `Fix`, when its steps cannot happen or its outcome is wrong. A bot finding has no reviewer and appears on no page, so it has no scenario.
- **Ban code words from the plain layer.** Rejected: some changes cannot be told without a name, such as two findings on the same function. A short description serves the reader better than a paraphrase.
- **Hide inline citations in the renderer.** Rejected: the renderer would have to rewrite the agents' sentences.

## Consequences

- Every finding has a scenario, dismissed ones included, so reviewers write more.
- A scenario has one or two sentences of setup, then one or two each for Before and Now, or for Goes wrong and Once fixed.
- A change that no user sees gets a scenario about the next developer or the calling code. A re-review's entries get scenarios too.
- `Other changes` moves into the technical part as it is.
- The walkthrough gets the same change entries, and its reply lists the plain titles.
