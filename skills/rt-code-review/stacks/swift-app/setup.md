# Setup: swift-app

For the main session only.

## Markers

The skill picks this stack when the list-files command lists `Package.swift` or `<name>.xcodeproj/project.pbxproj` at the repo root.

## Stack settings

The skill reads these at the head with the read-a-file command, from `Package.swift` and every `*.xcodeproj/project.pbxproj` that the list-files command lists, and puts them in the target block:

| Setting | `Package.swift` | `.pbxproj` |
|---|---|---|
| Language mode | `swiftLanguageModes`, `swiftLanguageVersions` or `-swift-version` | `SWIFT_VERSION` |
| Strict concurrency | `StrictConcurrency` feature flag | `SWIFT_STRICT_CONCURRENCY` |
| Default isolation | `.defaultIsolation(...)` | `SWIFT_DEFAULT_ACTOR_ISOLATION` |
| Upcoming features | `.enableUpcomingFeature(...)` | `SWIFT_UPCOMING_FEATURE_*` |
| Deployment target | `platforms` | `*_DEPLOYMENT_TARGET` |

Write `unknown` for a setting you cannot find; `// swift-tools-version:` is not a reliable proxy for the language mode. Where targets differ, list each target's values. When neither file is in the repo, as when the user passed `swift-app` as an argument, write `none`.

## Test command

The build and test steps that the repo documents, with each setup step they name, such as a gitignored file to copy from the main checkout. Without them, `swift test` for a `Package.swift`, or `xcodebuild test` with the scheme from `xcodebuild -list` and an available simulator for an Xcode project. A tool that is not installed, as on a Linux machine, is a pass that did not run. Shut down each simulator that the pass booted.

## Fix checks

After the last fix of an `rt-fix-findings` run, one session has the machine, so run one build and test pass with the test command.

## Coverage

In a first review, the main session alone makes the **coverage report**, once (ADR 0018). `<run>` is the run folder of step 4 of `SKILL.md`: name it and make it now. `<work>` is `/tmp/rt-code-review/coverage/<repo>`, kept between runs with the DerivedData folder, so a later run of the repo builds warm. The pass has a cap of 15 minutes. When it reaches the cap, or finds no Xcode or no simulator, or the build fails after the setup steps, it ends with a reason, and the review continues.

1. **Export** the head to an empty `<work>/new`, so the user's checkout stays as it is: `git archive <head> | tar -x -C <work>/new` in PR and Ref mode, and in Branch work the files that `git ls-files -co --exclude-standard` lists and that exist. Do the setup steps of the test command in `new`. Then `rsync -r --checksum --delete <work>/new/ <work>/src/`: an unchanged file keeps its time, so the build skips it. **Done when** `src` holds the head and each file that the setup steps copy.
2. **Test** in `src`: the test command, through `xcodebuild` (it also opens a `Package.swift`), with `-enableCodeCoverage YES`, `-resultBundlePath <work>/tests.xcresult`, and `-derivedDataPath /tmp/rt-code-review/derived-data/<repo>` in place of any DerivedData path the repo gives. Keep that folder: the next run of the repo is faster. **Done when** the result bundle exists, or the pass ended.
3. **Report.** Write `<run>/coverage.md`. Use each production file (step 2 of `SKILL.md`) that has added lines: the `+` lines of the target block's diff command with `-U0`, and in Branch work each line of an untracked file. Read the file's lines with `xcrun xccov view --archive --file <work>/src/<path> --json <work>/tests.xcresult`: each line has `isExecutable`, `executionCount` and `subranges`. An added executable line **ran 0 times** when its count is 0. It **ran in part** when its count is above 0 and a subrange's count is 0, as when a `guard` ran and its `else` did not. Write facts only, in this shape:

   ```
   # Coverage: <head>
   <n> tests, <n> failed, <minutes> min, xcrun xccov
   - `<path>`: ran 0 times: 26-138, 419-420; ran in part: 177, 483
   - `<path>`: every added line ran
   - `<path>`: no coverage data: <why, such as "not Swift" or "not in the result bundle">
   ```

   A range joins added lines that ran 0 times, across lines that are not executable. Take the test counts from `xcrun xcresulttool get test-results summary --path <work>/tests.xcresult`, not from the log. **Done when** each such production file has one line.
4. **Clean up.** Delete `<work>/new` and `<work>/tests.xcresult`. Keep `<work>/src` and the DerivedData folder. Add one line to the target block: `Coverage: <run>/coverage.md`, or `Coverage: not run: <reason>` when the pass ended before step 3. **Done when** the target block has its `Coverage:` line.
