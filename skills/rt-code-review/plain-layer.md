# Plain layer

The **plain layer** is what a reader who knows the app, but has never opened its code, reads first: every title, the Overview, the reversibility lines, a change entry's `Why` and scenario, a finding's `What`, `Why` and scenario, and a verifier's `Reason`. The **technical part** sits under it, collapsed: the code views, `Where`, `Fix`, `Checked`, `Structure`, `Evidence` and every citation.

- **Tell what a person sees.** Write about screens, taps, messages, saved data and what the app does next, before how the code does it.
- **Cite in the technical part.** File paths and line numbers go in `Where`, `Where in the code` or `Evidence`; the plain layer names the behavior, and the technical part says where it lives.
- **Describe each technical term.** Any word is allowed. At the first use of a word the reader may not know, such as a function or type name, a library's word, `async` or a race, add what it is or does in a few words: "`loggedInUserId()` (asks the subscription service who is signed in)". Each change entry and each finding counts on its own, because readers jump straight to one. Use a code name when the reader needs it, such as to tell two parts apart or to connect two findings; otherwise say what the code does.
- **Titles name the effect**: "Deleted accounts lose Pro at once", not "A check asks the store for its user".

## Scenario

A **scenario** tells one change entry or one finding through a person's steps, in three lines:

- **Scenario:** 1 or 2 sentences: a named person and what they do, with real values ("Ana deletes her account, then opens the app offline the next day").
- Two outcomes, 1 or 2 sentences each: what that person sees, or what happens next.
  - A change entry: **Before** (at BASE) and **Now** (at the head).
  - A finding: **Goes wrong** (with the issue) and **Once fixed**.

When no user sees the change or the issue, the person is the next developer, or the code that calls it: "A developer adds a third store, and…". Every step is one the code can reach.
