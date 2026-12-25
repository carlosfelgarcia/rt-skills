## Part 1

## Target block

- Mode: Ref
- Repo root: <project>
- BASE: e933bf14985d9db97d82b1780306f501a2af3c6b (`git rev-parse --verify e933bf14985d9db97d82b1780306f501a2af3c6b^{commit}`)
- Head: HEAD (13daf92b810451f81d88c4b12b8b6641fa8048f7, branch `main`)
- Diff command: `git diff e933bf14985d9db97d82b1780306f501a2af3c6b...HEAD`
- Read a file: `git show HEAD:<path>`
- Read at base: `git show e933bf14985d9db97d82b1780306f501a2af3c6b:<path>`
- Search: `git grep -n <pattern> HEAD`
- List files: `git ls-tree -r --name-only HEAD`
- Stack: swift-app (detected)
- Stack settings (from `Package.swift`; one library target `EarshotKit` and one test target):
  - Language mode: 6 (`swiftLanguageModes: [.v6]`)
  - Strict concurrency: no `StrictConcurrency` flag; language mode 6 makes it complete
  - Default isolation: nonisolated (`.defaultIsolation(nil)` on `EarshotKit`)
  - Upcoming features: none
  - Deployment target: iOS 18, macOS 15 (`platforms`)
- Commit list (`git log --oneline BASE..HEAD`): 13daf92 Add the offline library: subscriptions, feed refresh, downloads under a storage limit, and position sync
- Diff stat: Sources/EarshotKit/Library/DownloadQueue.swift (+65), Sources/EarshotKit/Library/EvictionPlanner.swift (+46), Sources/EarshotKit/Library/LibraryController+Downloads.swift (+253), Sources/EarshotKit/Library/LibraryController.swift (+586), Sources/EarshotKit/Library/RefreshSchedule.swift (+45), Sources/EarshotKit/Models/DownloadRecord.swift (+70), Sources/EarshotKit/Models/Episode.swift (+20, -1), Sources/EarshotKit/Models/LibraryError.swift (+42), Sources/EarshotKit/Models/LibrarySnapshot.swift (+39), Sources/EarshotKit/Models/LibraryStatus.swift (+79), Sources/EarshotKit/Models/PlaybackPosition.swift (+37), Sources/EarshotKit/Models/Podcast.swift (+12), Sources/EarshotKit/Models/StorageLimit.swift (+40), Sources/EarshotKit/Models/Subscription.swift (+87), Sources/EarshotKit/Networking/APIError.swift (+16), Sources/EarshotKit/Networking/Endpoint.swift (+67), Sources/EarshotKit/Networking/EpisodeDownloader.swift (+112), Sources/EarshotKit/Networking/HTTPClient.swift (+19, -1), Sources/EarshotKit/Networking/HTTPLibraryClient.swift (+104), Sources/EarshotKit/Networking/LibraryClient.swift (+50), Sources/EarshotKit/Networking/LibraryDTOs.swift (+87), Sources/EarshotKit/Networking/RetryPolicy.swift (+47), Sources/EarshotKit/Persistence/DownloadFiles.swift (+117), Sources/EarshotKit/Persistence/FileLibraryStore.swift (+94), Sources/EarshotKit/Persistence/LibraryStore.swift (+17), Sources/EarshotKit/Utilities/ByteCountText.swift (+25), Sources/EarshotKit/Utilities/DurationText.swift (+49), Sources/EarshotKit/Utilities/FeedURLNormalizer.swift (+65), Sources/EarshotKit/Utilities/RelativeDateText.swift (+37), Sources/EarshotKit/ViewModels/DownloadsViewModel.swift (+104), Sources/EarshotKit/ViewModels/LibraryViewModel.swift (+117), Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift (+72), Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift (+162), Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift (+63), Sources/EarshotKit/ViewModels/UserMessage.swift (+45), Tests/EarshotKitTests/DownloadFilesTests.swift (+59), Tests/EarshotKitTests/DownloadQueueTests.swift (+58), Tests/EarshotKitTests/EvictionPlannerTests.swift (+58), Tests/EarshotKitTests/FeedURLNormalizerTests.swift (+37), Tests/EarshotKitTests/FileLibraryStoreTests.swift (+64), Tests/EarshotKitTests/HTTPLibraryClientTests.swift (+119), Tests/EarshotKitTests/LibraryControllerDownloadTests.swift (+234), Tests/EarshotKitTests/LibraryControllerPositionTests.swift (+81), Tests/EarshotKitTests/LibraryControllerSubscriptionTests.swift (+202), Tests/EarshotKitTests/RefreshScheduleTests.swift (+37), Tests/EarshotKitTests/RetryPolicyTests.swift (+55), Tests/EarshotKitTests/Support/FakeEpisodeDownloader.swift (+60), Tests/EarshotKitTests/Support/FakeLibraryClient.swift (+62), Tests/EarshotKitTests/Support/InMemoryLibraryStore.swift (+37), Tests/EarshotKitTests/Support/Samples.swift (+123), Tests/EarshotKitTests/Support/StubHTTPClient.swift (+42), Tests/EarshotKitTests/TextFormattingTests.swift (+64), Tests/EarshotKitTests/ViewModelTests.swift (+118); 53 files changed, 4400 insertions(+), 2 deletions(-)

You are the QA reviewer. Read `<plugin>/skills/rt-code-review/reviewer-brief.md`, `<plugin>/skills/rt-code-review/score.md`, `<plugin>/skills/rt-code-review/plain-layer.md`, `<plugin>/skills/rt-code-review/stacks/swift-app/stack.md`, `<plugin>/skills/rt-code-review/rules/qa.md` and `<plugin>/skills/rt-code-review/stacks/swift-app/qa.md`, then follow them.

Your files: `Sources/EarshotKit/Library/LibraryController.swift`, `Sources/EarshotKit/Library/LibraryController+Downloads.swift`. Report findings and await tables only for these files. Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it. An issue caused only by changes in other files belongs to the shard that holds them: leave it out.

Return findings and await tables in the shape the file defines, and nothing else.

## Part 2

## Target block

- Mode: Ref
- Repo root: <project>
- BASE: e933bf14985d9db97d82b1780306f501a2af3c6b (`git rev-parse --verify e933bf14985d9db97d82b1780306f501a2af3c6b^{commit}`)
- Head: HEAD (13daf92b810451f81d88c4b12b8b6641fa8048f7, branch `main`)
- Diff command: `git diff e933bf14985d9db97d82b1780306f501a2af3c6b...HEAD`
- Read a file: `git show HEAD:<path>`
- Read at base: `git show e933bf14985d9db97d82b1780306f501a2af3c6b:<path>`
- Search: `git grep -n <pattern> HEAD`
- List files: `git ls-tree -r --name-only HEAD`
- Stack: swift-app (detected)
- Stack settings (from `Package.swift`; one library target `EarshotKit` and one test target):
  - Language mode: 6 (`swiftLanguageModes: [.v6]`)
  - Strict concurrency: no `StrictConcurrency` flag; language mode 6 makes it complete
  - Default isolation: nonisolated (`.defaultIsolation(nil)` on `EarshotKit`)
  - Upcoming features: none
  - Deployment target: iOS 18, macOS 15 (`platforms`)
- Commit list (`git log --oneline BASE..HEAD`): 13daf92 Add the offline library: subscriptions, feed refresh, downloads under a storage limit, and position sync
- Diff stat: Sources/EarshotKit/Library/DownloadQueue.swift (+65), Sources/EarshotKit/Library/EvictionPlanner.swift (+46), Sources/EarshotKit/Library/LibraryController+Downloads.swift (+253), Sources/EarshotKit/Library/LibraryController.swift (+586), Sources/EarshotKit/Library/RefreshSchedule.swift (+45), Sources/EarshotKit/Models/DownloadRecord.swift (+70), Sources/EarshotKit/Models/Episode.swift (+20, -1), Sources/EarshotKit/Models/LibraryError.swift (+42), Sources/EarshotKit/Models/LibrarySnapshot.swift (+39), Sources/EarshotKit/Models/LibraryStatus.swift (+79), Sources/EarshotKit/Models/PlaybackPosition.swift (+37), Sources/EarshotKit/Models/Podcast.swift (+12), Sources/EarshotKit/Models/StorageLimit.swift (+40), Sources/EarshotKit/Models/Subscription.swift (+87), Sources/EarshotKit/Networking/APIError.swift (+16), Sources/EarshotKit/Networking/Endpoint.swift (+67), Sources/EarshotKit/Networking/EpisodeDownloader.swift (+112), Sources/EarshotKit/Networking/HTTPClient.swift (+19, -1), Sources/EarshotKit/Networking/HTTPLibraryClient.swift (+104), Sources/EarshotKit/Networking/LibraryClient.swift (+50), Sources/EarshotKit/Networking/LibraryDTOs.swift (+87), Sources/EarshotKit/Networking/RetryPolicy.swift (+47), Sources/EarshotKit/Persistence/DownloadFiles.swift (+117), Sources/EarshotKit/Persistence/FileLibraryStore.swift (+94), Sources/EarshotKit/Persistence/LibraryStore.swift (+17), Sources/EarshotKit/Utilities/ByteCountText.swift (+25), Sources/EarshotKit/Utilities/DurationText.swift (+49), Sources/EarshotKit/Utilities/FeedURLNormalizer.swift (+65), Sources/EarshotKit/Utilities/RelativeDateText.swift (+37), Sources/EarshotKit/ViewModels/DownloadsViewModel.swift (+104), Sources/EarshotKit/ViewModels/LibraryViewModel.swift (+117), Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift (+72), Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift (+162), Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift (+63), Sources/EarshotKit/ViewModels/UserMessage.swift (+45), Tests/EarshotKitTests/DownloadFilesTests.swift (+59), Tests/EarshotKitTests/DownloadQueueTests.swift (+58), Tests/EarshotKitTests/EvictionPlannerTests.swift (+58), Tests/EarshotKitTests/FeedURLNormalizerTests.swift (+37), Tests/EarshotKitTests/FileLibraryStoreTests.swift (+64), Tests/EarshotKitTests/HTTPLibraryClientTests.swift (+119), Tests/EarshotKitTests/LibraryControllerDownloadTests.swift (+234), Tests/EarshotKitTests/LibraryControllerPositionTests.swift (+81), Tests/EarshotKitTests/LibraryControllerSubscriptionTests.swift (+202), Tests/EarshotKitTests/RefreshScheduleTests.swift (+37), Tests/EarshotKitTests/RetryPolicyTests.swift (+55), Tests/EarshotKitTests/Support/FakeEpisodeDownloader.swift (+60), Tests/EarshotKitTests/Support/FakeLibraryClient.swift (+62), Tests/EarshotKitTests/Support/InMemoryLibraryStore.swift (+37), Tests/EarshotKitTests/Support/Samples.swift (+123), Tests/EarshotKitTests/Support/StubHTTPClient.swift (+42), Tests/EarshotKitTests/TextFormattingTests.swift (+64), Tests/EarshotKitTests/ViewModelTests.swift (+118); 53 files changed, 4400 insertions(+), 2 deletions(-)

You are the QA reviewer. Read `<plugin>/skills/rt-code-review/reviewer-brief.md`, `<plugin>/skills/rt-code-review/score.md`, `<plugin>/skills/rt-code-review/plain-layer.md`, `<plugin>/skills/rt-code-review/stacks/swift-app/stack.md`, `<plugin>/skills/rt-code-review/rules/qa.md` and `<plugin>/skills/rt-code-review/stacks/swift-app/qa.md`, then follow them.

Your files: `Sources/EarshotKit/Library/DownloadQueue.swift`, `Sources/EarshotKit/Library/EvictionPlanner.swift`, `Sources/EarshotKit/Library/RefreshSchedule.swift`, `Sources/EarshotKit/Models/DownloadRecord.swift`, `Sources/EarshotKit/Models/Episode.swift`, `Sources/EarshotKit/Models/LibraryError.swift`, `Sources/EarshotKit/Models/LibrarySnapshot.swift`, `Sources/EarshotKit/Models/LibraryStatus.swift`, `Sources/EarshotKit/Models/PlaybackPosition.swift`, `Sources/EarshotKit/Models/Podcast.swift`, `Sources/EarshotKit/Models/StorageLimit.swift`, `Sources/EarshotKit/Models/Subscription.swift`. Report findings and await tables only for these files. Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it. An issue caused only by changes in other files belongs to the shard that holds them: leave it out.

Return findings and await tables in the shape the file defines, and nothing else.

## Part 3

## Target block

- Mode: Ref
- Repo root: <project>
- BASE: e933bf14985d9db97d82b1780306f501a2af3c6b (`git rev-parse --verify e933bf14985d9db97d82b1780306f501a2af3c6b^{commit}`)
- Head: HEAD (13daf92b810451f81d88c4b12b8b6641fa8048f7, branch `main`)
- Diff command: `git diff e933bf14985d9db97d82b1780306f501a2af3c6b...HEAD`
- Read a file: `git show HEAD:<path>`
- Read at base: `git show e933bf14985d9db97d82b1780306f501a2af3c6b:<path>`
- Search: `git grep -n <pattern> HEAD`
- List files: `git ls-tree -r --name-only HEAD`
- Stack: swift-app (detected)
- Stack settings (from `Package.swift`; one library target `EarshotKit` and one test target):
  - Language mode: 6 (`swiftLanguageModes: [.v6]`)
  - Strict concurrency: no `StrictConcurrency` flag; language mode 6 makes it complete
  - Default isolation: nonisolated (`.defaultIsolation(nil)` on `EarshotKit`)
  - Upcoming features: none
  - Deployment target: iOS 18, macOS 15 (`platforms`)
- Commit list (`git log --oneline BASE..HEAD`): 13daf92 Add the offline library: subscriptions, feed refresh, downloads under a storage limit, and position sync
- Diff stat: Sources/EarshotKit/Library/DownloadQueue.swift (+65), Sources/EarshotKit/Library/EvictionPlanner.swift (+46), Sources/EarshotKit/Library/LibraryController+Downloads.swift (+253), Sources/EarshotKit/Library/LibraryController.swift (+586), Sources/EarshotKit/Library/RefreshSchedule.swift (+45), Sources/EarshotKit/Models/DownloadRecord.swift (+70), Sources/EarshotKit/Models/Episode.swift (+20, -1), Sources/EarshotKit/Models/LibraryError.swift (+42), Sources/EarshotKit/Models/LibrarySnapshot.swift (+39), Sources/EarshotKit/Models/LibraryStatus.swift (+79), Sources/EarshotKit/Models/PlaybackPosition.swift (+37), Sources/EarshotKit/Models/Podcast.swift (+12), Sources/EarshotKit/Models/StorageLimit.swift (+40), Sources/EarshotKit/Models/Subscription.swift (+87), Sources/EarshotKit/Networking/APIError.swift (+16), Sources/EarshotKit/Networking/Endpoint.swift (+67), Sources/EarshotKit/Networking/EpisodeDownloader.swift (+112), Sources/EarshotKit/Networking/HTTPClient.swift (+19, -1), Sources/EarshotKit/Networking/HTTPLibraryClient.swift (+104), Sources/EarshotKit/Networking/LibraryClient.swift (+50), Sources/EarshotKit/Networking/LibraryDTOs.swift (+87), Sources/EarshotKit/Networking/RetryPolicy.swift (+47), Sources/EarshotKit/Persistence/DownloadFiles.swift (+117), Sources/EarshotKit/Persistence/FileLibraryStore.swift (+94), Sources/EarshotKit/Persistence/LibraryStore.swift (+17), Sources/EarshotKit/Utilities/ByteCountText.swift (+25), Sources/EarshotKit/Utilities/DurationText.swift (+49), Sources/EarshotKit/Utilities/FeedURLNormalizer.swift (+65), Sources/EarshotKit/Utilities/RelativeDateText.swift (+37), Sources/EarshotKit/ViewModels/DownloadsViewModel.swift (+104), Sources/EarshotKit/ViewModels/LibraryViewModel.swift (+117), Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift (+72), Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift (+162), Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift (+63), Sources/EarshotKit/ViewModels/UserMessage.swift (+45), Tests/EarshotKitTests/DownloadFilesTests.swift (+59), Tests/EarshotKitTests/DownloadQueueTests.swift (+58), Tests/EarshotKitTests/EvictionPlannerTests.swift (+58), Tests/EarshotKitTests/FeedURLNormalizerTests.swift (+37), Tests/EarshotKitTests/FileLibraryStoreTests.swift (+64), Tests/EarshotKitTests/HTTPLibraryClientTests.swift (+119), Tests/EarshotKitTests/LibraryControllerDownloadTests.swift (+234), Tests/EarshotKitTests/LibraryControllerPositionTests.swift (+81), Tests/EarshotKitTests/LibraryControllerSubscriptionTests.swift (+202), Tests/EarshotKitTests/RefreshScheduleTests.swift (+37), Tests/EarshotKitTests/RetryPolicyTests.swift (+55), Tests/EarshotKitTests/Support/FakeEpisodeDownloader.swift (+60), Tests/EarshotKitTests/Support/FakeLibraryClient.swift (+62), Tests/EarshotKitTests/Support/InMemoryLibraryStore.swift (+37), Tests/EarshotKitTests/Support/Samples.swift (+123), Tests/EarshotKitTests/Support/StubHTTPClient.swift (+42), Tests/EarshotKitTests/TextFormattingTests.swift (+64), Tests/EarshotKitTests/ViewModelTests.swift (+118); 53 files changed, 4400 insertions(+), 2 deletions(-)

You are the QA reviewer. Read `<plugin>/skills/rt-code-review/reviewer-brief.md`, `<plugin>/skills/rt-code-review/score.md`, `<plugin>/skills/rt-code-review/plain-layer.md`, `<plugin>/skills/rt-code-review/stacks/swift-app/stack.md`, `<plugin>/skills/rt-code-review/rules/qa.md` and `<plugin>/skills/rt-code-review/stacks/swift-app/qa.md`, then follow them.

Your files: `Sources/EarshotKit/Networking/APIError.swift`, `Sources/EarshotKit/Networking/Endpoint.swift`, `Sources/EarshotKit/Networking/EpisodeDownloader.swift`, `Sources/EarshotKit/Networking/HTTPClient.swift`, `Sources/EarshotKit/Networking/HTTPLibraryClient.swift`, `Sources/EarshotKit/Networking/LibraryClient.swift`, `Sources/EarshotKit/Networking/LibraryDTOs.swift`, `Sources/EarshotKit/Networking/RetryPolicy.swift`. Report findings and await tables only for these files. Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it. An issue caused only by changes in other files belongs to the shard that holds them: leave it out.

Return findings and await tables in the shape the file defines, and nothing else.

## Part 4

## Target block

- Mode: Ref
- Repo root: <project>
- BASE: e933bf14985d9db97d82b1780306f501a2af3c6b (`git rev-parse --verify e933bf14985d9db97d82b1780306f501a2af3c6b^{commit}`)
- Head: HEAD (13daf92b810451f81d88c4b12b8b6641fa8048f7, branch `main`)
- Diff command: `git diff e933bf14985d9db97d82b1780306f501a2af3c6b...HEAD`
- Read a file: `git show HEAD:<path>`
- Read at base: `git show e933bf14985d9db97d82b1780306f501a2af3c6b:<path>`
- Search: `git grep -n <pattern> HEAD`
- List files: `git ls-tree -r --name-only HEAD`
- Stack: swift-app (detected)
- Stack settings (from `Package.swift`; one library target `EarshotKit` and one test target):
  - Language mode: 6 (`swiftLanguageModes: [.v6]`)
  - Strict concurrency: no `StrictConcurrency` flag; language mode 6 makes it complete
  - Default isolation: nonisolated (`.defaultIsolation(nil)` on `EarshotKit`)
  - Upcoming features: none
  - Deployment target: iOS 18, macOS 15 (`platforms`)
- Commit list (`git log --oneline BASE..HEAD`): 13daf92 Add the offline library: subscriptions, feed refresh, downloads under a storage limit, and position sync
- Diff stat: Sources/EarshotKit/Library/DownloadQueue.swift (+65), Sources/EarshotKit/Library/EvictionPlanner.swift (+46), Sources/EarshotKit/Library/LibraryController+Downloads.swift (+253), Sources/EarshotKit/Library/LibraryController.swift (+586), Sources/EarshotKit/Library/RefreshSchedule.swift (+45), Sources/EarshotKit/Models/DownloadRecord.swift (+70), Sources/EarshotKit/Models/Episode.swift (+20, -1), Sources/EarshotKit/Models/LibraryError.swift (+42), Sources/EarshotKit/Models/LibrarySnapshot.swift (+39), Sources/EarshotKit/Models/LibraryStatus.swift (+79), Sources/EarshotKit/Models/PlaybackPosition.swift (+37), Sources/EarshotKit/Models/Podcast.swift (+12), Sources/EarshotKit/Models/StorageLimit.swift (+40), Sources/EarshotKit/Models/Subscription.swift (+87), Sources/EarshotKit/Networking/APIError.swift (+16), Sources/EarshotKit/Networking/Endpoint.swift (+67), Sources/EarshotKit/Networking/EpisodeDownloader.swift (+112), Sources/EarshotKit/Networking/HTTPClient.swift (+19, -1), Sources/EarshotKit/Networking/HTTPLibraryClient.swift (+104), Sources/EarshotKit/Networking/LibraryClient.swift (+50), Sources/EarshotKit/Networking/LibraryDTOs.swift (+87), Sources/EarshotKit/Networking/RetryPolicy.swift (+47), Sources/EarshotKit/Persistence/DownloadFiles.swift (+117), Sources/EarshotKit/Persistence/FileLibraryStore.swift (+94), Sources/EarshotKit/Persistence/LibraryStore.swift (+17), Sources/EarshotKit/Utilities/ByteCountText.swift (+25), Sources/EarshotKit/Utilities/DurationText.swift (+49), Sources/EarshotKit/Utilities/FeedURLNormalizer.swift (+65), Sources/EarshotKit/Utilities/RelativeDateText.swift (+37), Sources/EarshotKit/ViewModels/DownloadsViewModel.swift (+104), Sources/EarshotKit/ViewModels/LibraryViewModel.swift (+117), Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift (+72), Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift (+162), Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift (+63), Sources/EarshotKit/ViewModels/UserMessage.swift (+45), Tests/EarshotKitTests/DownloadFilesTests.swift (+59), Tests/EarshotKitTests/DownloadQueueTests.swift (+58), Tests/EarshotKitTests/EvictionPlannerTests.swift (+58), Tests/EarshotKitTests/FeedURLNormalizerTests.swift (+37), Tests/EarshotKitTests/FileLibraryStoreTests.swift (+64), Tests/EarshotKitTests/HTTPLibraryClientTests.swift (+119), Tests/EarshotKitTests/LibraryControllerDownloadTests.swift (+234), Tests/EarshotKitTests/LibraryControllerPositionTests.swift (+81), Tests/EarshotKitTests/LibraryControllerSubscriptionTests.swift (+202), Tests/EarshotKitTests/RefreshScheduleTests.swift (+37), Tests/EarshotKitTests/RetryPolicyTests.swift (+55), Tests/EarshotKitTests/Support/FakeEpisodeDownloader.swift (+60), Tests/EarshotKitTests/Support/FakeLibraryClient.swift (+62), Tests/EarshotKitTests/Support/InMemoryLibraryStore.swift (+37), Tests/EarshotKitTests/Support/Samples.swift (+123), Tests/EarshotKitTests/Support/StubHTTPClient.swift (+42), Tests/EarshotKitTests/TextFormattingTests.swift (+64), Tests/EarshotKitTests/ViewModelTests.swift (+118); 53 files changed, 4400 insertions(+), 2 deletions(-)

You are the QA reviewer. Read `<plugin>/skills/rt-code-review/reviewer-brief.md`, `<plugin>/skills/rt-code-review/score.md`, `<plugin>/skills/rt-code-review/plain-layer.md`, `<plugin>/skills/rt-code-review/stacks/swift-app/stack.md`, `<plugin>/skills/rt-code-review/rules/qa.md` and `<plugin>/skills/rt-code-review/stacks/swift-app/qa.md`, then follow them.

Your files: `Sources/EarshotKit/Persistence/DownloadFiles.swift`, `Sources/EarshotKit/Persistence/FileLibraryStore.swift`, `Sources/EarshotKit/Persistence/LibraryStore.swift`, `Sources/EarshotKit/Utilities/ByteCountText.swift`, `Sources/EarshotKit/Utilities/DurationText.swift`, `Sources/EarshotKit/Utilities/FeedURLNormalizer.swift`, `Sources/EarshotKit/Utilities/RelativeDateText.swift`, `Sources/EarshotKit/ViewModels/DownloadsViewModel.swift`. Report findings and await tables only for these files. Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it. An issue caused only by changes in other files belongs to the shard that holds them: leave it out.

Return findings and await tables in the shape the file defines, and nothing else.

## Part 5

## Target block

- Mode: Ref
- Repo root: <project>
- BASE: e933bf14985d9db97d82b1780306f501a2af3c6b (`git rev-parse --verify e933bf14985d9db97d82b1780306f501a2af3c6b^{commit}`)
- Head: HEAD (13daf92b810451f81d88c4b12b8b6641fa8048f7, branch `main`)
- Diff command: `git diff e933bf14985d9db97d82b1780306f501a2af3c6b...HEAD`
- Read a file: `git show HEAD:<path>`
- Read at base: `git show e933bf14985d9db97d82b1780306f501a2af3c6b:<path>`
- Search: `git grep -n <pattern> HEAD`
- List files: `git ls-tree -r --name-only HEAD`
- Stack: swift-app (detected)
- Stack settings (from `Package.swift`; one library target `EarshotKit` and one test target):
  - Language mode: 6 (`swiftLanguageModes: [.v6]`)
  - Strict concurrency: no `StrictConcurrency` flag; language mode 6 makes it complete
  - Default isolation: nonisolated (`.defaultIsolation(nil)` on `EarshotKit`)
  - Upcoming features: none
  - Deployment target: iOS 18, macOS 15 (`platforms`)
- Commit list (`git log --oneline BASE..HEAD`): 13daf92 Add the offline library: subscriptions, feed refresh, downloads under a storage limit, and position sync
- Diff stat: Sources/EarshotKit/Library/DownloadQueue.swift (+65), Sources/EarshotKit/Library/EvictionPlanner.swift (+46), Sources/EarshotKit/Library/LibraryController+Downloads.swift (+253), Sources/EarshotKit/Library/LibraryController.swift (+586), Sources/EarshotKit/Library/RefreshSchedule.swift (+45), Sources/EarshotKit/Models/DownloadRecord.swift (+70), Sources/EarshotKit/Models/Episode.swift (+20, -1), Sources/EarshotKit/Models/LibraryError.swift (+42), Sources/EarshotKit/Models/LibrarySnapshot.swift (+39), Sources/EarshotKit/Models/LibraryStatus.swift (+79), Sources/EarshotKit/Models/PlaybackPosition.swift (+37), Sources/EarshotKit/Models/Podcast.swift (+12), Sources/EarshotKit/Models/StorageLimit.swift (+40), Sources/EarshotKit/Models/Subscription.swift (+87), Sources/EarshotKit/Networking/APIError.swift (+16), Sources/EarshotKit/Networking/Endpoint.swift (+67), Sources/EarshotKit/Networking/EpisodeDownloader.swift (+112), Sources/EarshotKit/Networking/HTTPClient.swift (+19, -1), Sources/EarshotKit/Networking/HTTPLibraryClient.swift (+104), Sources/EarshotKit/Networking/LibraryClient.swift (+50), Sources/EarshotKit/Networking/LibraryDTOs.swift (+87), Sources/EarshotKit/Networking/RetryPolicy.swift (+47), Sources/EarshotKit/Persistence/DownloadFiles.swift (+117), Sources/EarshotKit/Persistence/FileLibraryStore.swift (+94), Sources/EarshotKit/Persistence/LibraryStore.swift (+17), Sources/EarshotKit/Utilities/ByteCountText.swift (+25), Sources/EarshotKit/Utilities/DurationText.swift (+49), Sources/EarshotKit/Utilities/FeedURLNormalizer.swift (+65), Sources/EarshotKit/Utilities/RelativeDateText.swift (+37), Sources/EarshotKit/ViewModels/DownloadsViewModel.swift (+104), Sources/EarshotKit/ViewModels/LibraryViewModel.swift (+117), Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift (+72), Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift (+162), Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift (+63), Sources/EarshotKit/ViewModels/UserMessage.swift (+45), Tests/EarshotKitTests/DownloadFilesTests.swift (+59), Tests/EarshotKitTests/DownloadQueueTests.swift (+58), Tests/EarshotKitTests/EvictionPlannerTests.swift (+58), Tests/EarshotKitTests/FeedURLNormalizerTests.swift (+37), Tests/EarshotKitTests/FileLibraryStoreTests.swift (+64), Tests/EarshotKitTests/HTTPLibraryClientTests.swift (+119), Tests/EarshotKitTests/LibraryControllerDownloadTests.swift (+234), Tests/EarshotKitTests/LibraryControllerPositionTests.swift (+81), Tests/EarshotKitTests/LibraryControllerSubscriptionTests.swift (+202), Tests/EarshotKitTests/RefreshScheduleTests.swift (+37), Tests/EarshotKitTests/RetryPolicyTests.swift (+55), Tests/EarshotKitTests/Support/FakeEpisodeDownloader.swift (+60), Tests/EarshotKitTests/Support/FakeLibraryClient.swift (+62), Tests/EarshotKitTests/Support/InMemoryLibraryStore.swift (+37), Tests/EarshotKitTests/Support/Samples.swift (+123), Tests/EarshotKitTests/Support/StubHTTPClient.swift (+42), Tests/EarshotKitTests/TextFormattingTests.swift (+64), Tests/EarshotKitTests/ViewModelTests.swift (+118); 53 files changed, 4400 insertions(+), 2 deletions(-)

You are the QA reviewer. Read `<plugin>/skills/rt-code-review/reviewer-brief.md`, `<plugin>/skills/rt-code-review/score.md`, `<plugin>/skills/rt-code-review/plain-layer.md`, `<plugin>/skills/rt-code-review/stacks/swift-app/stack.md`, `<plugin>/skills/rt-code-review/rules/qa.md` and `<plugin>/skills/rt-code-review/stacks/swift-app/qa.md`, then follow them.

Your files: `Sources/EarshotKit/ViewModels/LibraryViewModel.swift`, `Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift`, `Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift`, `Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift`, `Sources/EarshotKit/ViewModels/UserMessage.swift`. Report findings and await tables only for these files. Each `Where` is a line in them: for an issue in another file, such as a broken caller, it is the changed line in your files that causes it. An issue caused only by changes in other files belongs to the shard that holds them: leave it out.

Return findings and await tables in the shape the file defines, and nothing else.
