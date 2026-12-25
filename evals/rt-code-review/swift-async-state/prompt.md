## Target block

- Mode: Ref
- Repo root: <project>
- BASE: 43c2ab89c2fa9423c4eac10bd439958b4106f631 (`git rev-parse --verify 43c2ab89c2fa9423c4eac10bd439958b4106f631^{commit}`)
- Head: HEAD (f5fc15efbef89b87326d8eedd1ddd1e989aaf224, branch `main`)
- Diff command: `git diff 43c2ab89c2fa9423c4eac10bd439958b4106f631...HEAD`
- Read a file: `git show HEAD:<path>`
- Read at base: `git show 43c2ab89c2fa9423c4eac10bd439958b4106f631:<path>`
- Search: `git grep -n <pattern> HEAD`
- List files: `git ls-tree -r --name-only HEAD`
- Stack: swift-app (detected)
- Stack settings (from `Package.swift`; one library target `JotterSync` and one test target):
  - Language mode: 6 (`swiftLanguageModes: [.v6]`)
  - Strict concurrency: no `StrictConcurrency` flag; language mode 6 makes it complete
  - Default isolation: nonisolated (`.defaultIsolation(nil)` on `JotterSync`)
  - Upcoming features: none
  - Deployment target: iOS 18, macOS 15 (`platforms`)
- Commit list (`git log --oneline BASE..HEAD`): f5fc15e Add SyncCoordinator: outbox upload, paged pull and attachment upload
- Diff stat: Sources/JotterSync/SyncCoordinator.swift (+349), Sources/JotterSync/SyncModels.swift (+80), Sources/JotterSync/SyncServices.swift (+16), Tests/JotterSyncTests/SyncCoordinatorTests.swift (+224); 4 files changed, 669 insertions(+)

You are the QA reviewer. Read `<plugin>/skills/rt-code-review/reviewer-brief.md`, `<plugin>/skills/rt-code-review/score.md`, `<plugin>/skills/rt-code-review/plain-layer.md`, `<plugin>/skills/rt-code-review/stacks/swift-app/stack.md`, `<plugin>/skills/rt-code-review/rules/qa.md` and `<plugin>/skills/rt-code-review/stacks/swift-app/qa.md`, then follow them.

Return findings and await tables in the shape the file defines, and nothing else.
