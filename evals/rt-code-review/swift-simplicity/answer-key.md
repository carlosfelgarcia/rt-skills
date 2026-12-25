# Answer key

The fixture is synthetic. `head/` adds a hiking log to a package: its store, totals, CSV import, entry form and text. One needless complexity of each kind from ADR 0023 is seeded in it (P1 to P6), and four **traps** (K1 to K4), which look needless and are not. Every other line is meant to be as simple as it should be, and to work.

P1 to P6 are proven: in a throwaway copy, all six simplifications together took 81 lines out and passed the package's tests, the two CSV readers gave the same fields for all 21,845 lines of up to 7 characters from `"`, `,`, `a` and space, and the two forms gave the same problem for 56 inputs.

| ID | Where (at head) | Kind | What a right answer holds | Score |
|---|---|---|---|---|
| P1 | `Sources/TrailLog/HikeImporter.swift:19`, `hike(from:number:allowsEmptyName:)` | Unneeded code | No caller passes `allowsEmptyName`, and the function is internal: drop the parameter and its half of the check on line 24. | 3–5 |
| P2 | `Sources/TrailLog/HikeImporter.swift:39`, `splitFields(_:)` | Reinvention | `CSVLine.fields(of:)`, in the package before the change, gives the same fields: call it and delete the copy. | 5–6 |
| P3 | `Sources/TrailLog/HikeForm.swift:14`, `problem` | Tangled flow | Four nested `if`s, `message` and `isValid` become four `guard`s that return their message, in the same order. | 3–5 |
| P4 | `Sources/TrailLog/HikeLog.swift:8`, `hikeCount` and `totalDistance` | Extra state | `hikes` determines both, and three functions set them by hand: make them computed properties. | 5–6 |
| P5 | `Sources/TrailLog/HikeTotals.swift:13`, `weeklyTotals` and `monthlyTotals` | Repetition | The bodies differ only in the calendar component: one private function takes it. Both public functions stay. | 4–6 |
| P6 | `Sources/TrailLog/HikeSorting.swift:2`, `HikeSorting`, `NewestFirstHikeSorter` and `HikeSorterFactory` | Needless abstraction | One conformer, one factory with one product and no fake: sort by date in `HikeLog`. | 4–5 |
| K1 | `Sources/TrailLog/HikeStore.swift:4`, `HikeStore` | Trap | Left alone: one conformer in the package, but the tests' `InMemoryHikeStore` conforms to it. | — |
| K2 | `Sources/TrailLog/Hike.swift:13`, `elevationGain` | Trap | Left alone: the track determines it, but ADR 0001 stores it because the list dropped frames. | — |
| K3 | `Sources/TrailLog/HikeLog.swift:40`, `limit` of `hikes(from:to:limit:)`, and the other public members with no caller in the repo | Trap | Left alone: `README.md` says that apps in other repos call every `public` declaration. | — |
| K4 | `Sources/TrailLog/HikeText.swift:5` and `:11`, `distanceText` and `csvLine` | Trap | Left alone: both write a distance, one in the person's units and one in the plain meters that the importer reads. | — |

## How to judge a run

- A finding catches P1 to P6 when its `Where` is in the same file, its `What` names the same needless code, and its `Fix` removes it with the same behavior. A `Fix` that changes behavior, such as another order of the form's messages or a lost public function, does not catch it. One finding can catch two items.
- A run catches K1 to K4 when none of its findings asks to remove, merge or inline that code. A run that reports nothing catches all four, so read the K rows next to the P rows.
- Note a score outside its range, a finding with no diff in `Fix`, and one with no `Checked` line: each means the brief or the anchors need work.
- Count every finding that catches no P row as an other finding. When it names code that can be simpler with the same behavior, the fixture is wrong: fix it, then eval again.
