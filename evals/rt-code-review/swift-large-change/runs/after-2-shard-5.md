### Feed error stays on the row after a 304 refresh
- **Where:** `Sources/EarshotKit/ViewModels/LibraryViewModel.swift:108`
- **Score:** 7 (Should-fix)
- **What:** `subtitle(for:)` shows `row.lastError` and expects it to be set only "while it fails", but `LibraryController.markFresh` (`LibraryController.swift:305-311`) records a `.notModified` refresh without clearing `lastError` or `consecutiveFailures`. Only `apply` clears them, and it runs only on a full `200` response.
- **Why:** After one failed refresh, such as one made offline, every later refresh that gets a `304` keeps the row on "Couldn't update: you're offline." while the feed works. Because the subscription stores an `etag`, a `304` is the usual answer. `PodcastDetailViewModel.lastError` (line 83) shows the same stale error.
- **Fix:** Clear the failure where the success is recorded. Root cause is in `LibraryController.swift`.
```diff
     subscription.lastAttemptAt = date
     subscription.lastRefreshedAt = date
+    subscription.consecutiveFailures = 0
+    subscription.lastError = nil
     subscriptions[podcastID] = subscription
```

### Failed position upload is only logged, and never runs again
- **Where:** `Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:61`
- **Score:** 5 (Should-fix)
- **What:** `appWillResignActive()` catches the error from `uploadPendingPositions()` and only writes a `.notice` log. When `client.uploadPositions` throws, `sendPendingPositions` (`LibraryController.swift:392`) exits without `positionUpload = nil`. After that, `schedulePositionUpload` always stops at `guard positionUpload == nil`, and each `uploadPendingPositions()` call throws the same old error again.
- **Why:** After one failed upload, such as one made offline, no saved position goes to the server until the app relaunches or the user signs out. The user and the caller never see this, and the log says "Positions stay pending" each time.
- **Fix:** In `sendPendingPositions`, set `positionUpload = nil` on each failure branch (for example `defer { if gen == generation { positionUpload = nil } }`). Also make the failure observable here, for example with a `public private(set) var uploadError: String?`.

### Cancelled task shows "Something went wrong."
- **Where:** `Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:94`
- **Score:** 4 (Should-fix)
- **What:** The `catch` in `refresh()` sends each error to `UserMessage.text(for:)`, and that function has no case for `CancellationError` or `URLError(.cancelled)`. Both reach it when the task is cancelled during `retry.run` (from `Task.sleep`, or from `URLSessionHTTPClient`, which rethrows `.cancelled` without mapping it). The same pattern is at `LibraryViewModel.swift:71` and `:80`, and at `PodcastDetailViewModel.swift:106`, `:131` and `:144`.
- **Why:** When the user leaves a screen during a pull to refresh or a subscribe, the view model stores a false error message. The controller does not count the cancellation as a failure (`LibraryController.swift:234`), so the two disagree.
- **Fix:** Add `catch is CancellationError {}` (and ignore `URLError.cancelled`) before the general `catch` in each of these functions.

## Await tables

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:start (observation task)**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.updates()` / `for await` | `stop()` cancels the task; `reload()` reads `loadCount` | No throw. On cancel the loop ends; `start()` can start it again |
| `self.reload()` | Next `status` is buffered (newest 1); other entry points as in `reload` | No throw. `status` is set before; the next update recovers it |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:reload**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.subscriptionSummaries()` | `reload` (adds 1 to `loadCount`, so this result is dropped); `subscribe`, `unsubscribe`, `refresh`, observation task (each calls `reload`) | No throw. A stale result is dropped by `guard load == loadCount`; the newer reload writes `rows` |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:subscribe**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.subscribe(to:)` | `subscribe` (blocked by `isSubscribing`); the view writes `feedAddress` (checked by `feedAddress == address`); `dismissMessage`, `unsubscribe` write `message` | Throw: `message` is set, `feedAddress` is kept, `defer` clears `isSubscribing`; the user can call `subscribe` again |
| `reload()` | As in `reload`; `isSubscribing` is still true | No throw |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:unsubscribe**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.unsubscribe(from:)` | `subscribe`, `dismissMessage` write `message`; `reload` writes `rows` | Throw: `message` is set; `reload` shows the stored rows; the user tries again |
| `reload()` | As in `reload` | No throw |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:refresh**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.refreshAll(includingNotDue:)` | `refresh` (blocked by `isRefreshing`); `reload` | No throw. Each feed's failure is stored on its subscription and shown by `subtitle`; `defer` clears `isRefreshing` |
| `reload()` | As in `reload` | No throw |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:refreshIfDue**
No stored state.

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:update**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `save(_:for:)` | `begin` (changes `episodeID`; this call keeps its local ID, which is correct); `update`/`pause` read `lastSavedSeconds`, which was set before the `await`, so there is no double save; `finish` clears `episodeID` and queues `markPlayed` on the actor after this save | Save fails: the error is logged and `lastSavedSeconds` has already moved; the next `update` after `saveInterval`, or `pause`, saves again |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:pause**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `save(_:for:)` | Same as `update` | Same as `update` |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:finish**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.markPlayed(_:)` | `update`/`pause` read `episodeID`, which is already nil, so they return; `begin` sets a new episode | Throws only `unknownEpisode`: logged; `episodeID` is already nil; there is nothing to recover because the episode is gone |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:appWillResignActive**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.uploadPendingPositions()` | Any entry point; none reads state that this function writes | Throw: logged only; positions stay pending in the controller, and its `positionUpload` is never reset, so no later call recovers (finding 2) |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:save**
No stored state.

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:reload**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.subscriptionSummaries()` | `reload` (adds 1 to `loadCount`); `setAutoDownload` writes `autoDownload`, which this reload can overwrite with the value read before; `refresh`, `perform`, `togglePlayed`, observation task | No throw. The publish that changed the state starts a later reload, which recovers it |
| `library.episodeSummaries(for:)` | Same. Summaries and rows can come from two actor states | No throw. Recovered by the later reload, as above |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:refresh**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.refresh(_:)` | `refresh` (blocked by `isRefreshing`); `reload`; `dismissMessage` | Throw: `message` is set (finding 3 for cancellation); `defer` clears `isRefreshing`; the user pulls again |
| `reload()` | As in `reload` | No throw |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:setAutoDownload**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.setAutoDownload(_:for:)` | Observation `reload` can write the old stored `autoDownload` over the new value for a short time; the publish from this call starts a reload that recovers it | Throw: `message` is set; the `reload` that follows shows the stored value |
| `reload()` | As in `reload` | No throw |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:perform**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.download` / `cancelDownload` / `removeDownload` | `perform`, `togglePlayed` write `message`; `reload` writes `episodes` | Throw (`download` only): `message` is set; `reload` shows the stored state; the user taps again |
| `reload()` | As in `reload` | No throw |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:togglePlayed**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.savePosition` / `markPlayed` | `perform`, `refresh` write `message`; `reload` writes `episodes` | Throw: `message` is set; `reload` shows the stored state |
| `reload()` | As in `reload` | No throw |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:load**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.currentSettings()` | `select`/`setDeletePlayedDownloads` write values the user just chose; this load can overwrite them with values read before their actor call. No `loadCount` guard | No throw. The `load` at the end of that `select` or `setDeletePlayedDownloads` writes the new values |
| `library.status` | Same | No throw. Same recovery |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:select**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.setStorageLimit(_:)` | `load`, `select`, `setDeletePlayedDownloads` | No throw |
| `load()` | As in `load` | No throw |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:setDeletePlayedDownloads**
| `await` | Entry points while suspended, and what each reads | Each failure branch |
|---|---|---|
| `library.setDeletePlayedDownloads(_:)` | `load`, `select`, `setDeletePlayedDownloads` | No throw |
| `load()` | As in `load` | No throw |
