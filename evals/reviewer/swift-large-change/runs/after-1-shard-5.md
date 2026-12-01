### NaN position stops all periodic saves
- **Where:** `Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:41`
- **Score:** 7 (Should-fix)
- **What:** `pause(at:)` and `begin(_:at:)` (line 25) store `seconds` in `lastSavedSeconds` without checking that it is finite. This finding assumes the player can pass a NaN time, as `CMTimeGetSeconds` does for an invalid `currentTime()` before the item is ready. With NaN stored, `abs(seconds - lastSavedSeconds) >= saveInterval` at line 31 is always false.
- **Why:** After one NaN pause or begin, `update(_:)` never saves again until the next pause with a finite time. `savePosition` rejects the NaN save with `invalidPosition`, and that error goes only to the log, so the listener silently loses the playback position.
- **Fix:**
```diff
     public func begin(_ episodeID: Episode.ID, at seconds: TimeInterval) {
         self.episodeID = episodeID
-        lastSavedSeconds = seconds
+        lastSavedSeconds = seconds.isFinite ? seconds : 0
     }
@@
     public func pause(at seconds: TimeInterval) async {
-        guard let episodeID else { return }
+        guard let episodeID, seconds.isFinite else { return }
         lastSavedSeconds = seconds
```

### Pull to refresh ends while the feed still refreshes
- **Where:** `Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:93`
- **Score:** 4 (Should-fix)
- **What:** When the feed is already refreshing, for example through `refreshAll()` from `refreshIfDue()` at launch, `library.refresh(podcastID)` returns at once (`guard refreshing.insert(podcastID).inserted else { return }`, `LibraryController.swift:217`). `refresh()` then sets `isRefreshing` back to false and reloads the old episodes. `reload()` also never copies `summary.isRefreshing`.
- **Why:** The refresh indicator stops before the new episodes arrive, and while the feed refreshes the screen shows nothing to tell the user so.
- **Fix:** In `reload()`, keep the summary's flag in its own property, for example `isFeedRefreshing = summary.isRefreshing`. Show the indicator while `isRefreshing || isFeedRefreshing`, and keep `isRefreshing` only as the guard against a second refresh.

### Feed decoding errors get a vague message
- **Where:** `Sources/EarshotKit/ViewModels/UserMessage.swift:13`
- **Score:** 4 (Should-fix)
- **What:** `text(for: any Error)` has no case for `APIError.decoding`, which `HTTPLibraryClient.fetchFeed` throws when the feed body does not decode. `APIError` does not conform to `LocalizedError`, so the error falls through to `default` and returns "Something went wrong."
- **Why:** When a subscribe or refresh gets a feed that is not valid, the alert hides the cause. On the same failure, the podcast row says "Couldn't update: the feed is not valid." because `RefreshFailure` maps `.decoding` to `.invalidFeed`.
- **Fix:**
```diff
         case APIError.status, APIError.invalidResponse, DownloadError.httpStatus:
             return "The server had a problem. Try again later."
+        case APIError.decoding:
+            return "This address did not return a valid podcast feed."
```

## Await tables

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:reload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.subscriptionSummaries()` (48) | `subscribe`, `unsubscribe`, `refresh` and the observation task in `start()` each start a reload, which increments `loadCount`. The view reads `rows`, which stays at the last whole result. | Does not throw. `guard load == loadCount` drops an older result, and the newest load sets `rows`. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:subscribe**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.subscribe(to:)` (67) | `subscribe` is blocked because `canSubscribe` reads `isSubscribing == true`. The view can write `feedAddress`, which line 68 checks again. Observation reloads write only `rows`. | On a throw (including the normalizer at 66): `feedAddress` stays, `message` is set, `defer` resets `isSubscribing`, and the `reload()` at 74 shows the stored rows. |
| `await reload()` (74) | Same as above. | Does not throw. `defer` resets `isSubscribing`. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:unsubscribe**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.unsubscribe(from:)` (79) | Other entry points can write `message`, and the last writer wins. Observation reloads write `rows`. | On a throw: `message` is set and `reload()` at 83 shows the stored rows. |
| `await reload()` (83) | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:refresh**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.refreshAll(includingNotDue: true)` (91) | `refresh` is blocked because it reads `isRefreshing == true`. Observation reloads write `rows`. | Does not throw, because `refreshAll` records feed errors on each subscription. `defer` resets `isRefreshing`. |
| `await reload()` (92) | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:refreshIfDue**
No stored state. It writes no field of the view model.

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:update**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await save(seconds, for: episodeID)` (35) | `update` and `pause` read `lastSavedSeconds`, which is set before the `await`. `begin` and `finish` write `episodeID`, but the save uses the local copy. | `save` does not throw. When the save fails, `lastSavedSeconds` holds a position that was not saved. The next save after `saveInterval`, or `pause`, recovers it, unless that value is NaN (finding above). |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:pause**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await save(seconds, for: episodeID)` (42) | Same as `update`. | Same as `update`. |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:finish**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.markPlayed(episodeID)` (50) | `update` and `pause` read `episodeID == nil` and do nothing. `begin` can set a new episode, and nothing writes it after the `await`. | On a throw: `episodeID` is already nil and the episode is not marked played. The error is only logged. `markPlayed` throws only `unknownEpisode`, so there is no state to recover. |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:appWillResignActive**
No stored state. It writes no field of the view model.

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:save**
No stored state. It writes no field of the view model.

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:reload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.subscriptionSummaries()` (70) | Other actions and the observation task start reloads, which increment `loadCount`. The view reads fields that are still from the last whole load. | Does not throw. The newest load wins at line 72. |
| `await library.episodeSummaries(for:)` (71) | Same as above. The library can change between the two reads, so the summary and the episodes can come from two states. | Does not throw. The `publish()` from that change starts a reload that recovers it, but only while `start()` runs. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:refresh**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.refresh(podcastID)` (93) | `refresh` is blocked because it reads `isRefreshing`. Reloads write the episode fields. | On a throw: `message` is set, `defer` resets `isRefreshing`, and `reload()` at 97 follows. When the feed is already refreshing, the call returns early (finding above). |
| `await reload()` (97) | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:setAutoDownload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.setAutoDownload(_:for:)` (105) | A reload that the observation task started earlier can write the old `autoDownload` over the value set at line 103. The reload at 109 recovers it. | On a throw: `autoDownload` keeps the value set at 103 and `message` is set. The `reload()` at 109 restores the stored value. |
| `await reload()` (109) | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:perform**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.download` / `await library.cancelDownload` / `await library.removeDownload` (125–129) | Other actions write `message`. Reloads write `episodes`. | On a throw (download only): `message` is set and `reload()` at 134 shows the stored state. |
| `await reload()` (134) | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:togglePlayed**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `try await library.savePosition` / `try await library.markPlayed` (140, 142) | Other actions write `message`. Reloads write `episodes`. The function reads only the `episode` value that was passed in. | On a throw: `message` is set and `reload()` at 147 follows. |
| `await reload()` (147) | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:load**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.currentSettings()` (30) | `select` and `setDeletePlayedDownloads` write `limit` or `deletePlayedDownloads`, then start their own `load()`. There is no load counter. | Does not throw. An older load can assign settings it read before a newer select. The newer select's own load runs later, because the actor runs calls in order, and corrects the values. |
| `await library.status` (31) | Same as above. Settings and `usedBytes` come from two separate reads. | Does not throw. |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:select**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.setStorageLimit(newLimit)` (40) | Another `select` or `setDeletePlayedDownloads` can write `limit` or `deletePlayedDownloads`. `warning` and `options` read `limit`. | Does not throw. The `load()` at 41 reads the stored values again. |
| `await load()` (41) | As in `load`. | Does not throw. |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:setDeletePlayedDownloads**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| `await library.setDeletePlayedDownloads(enabled)` (46) | Same as `select`. | Does not throw. The `load()` at 47 reads the stored values again. |
| `await load()` (47) | As in `load`. | Does not throw. |
