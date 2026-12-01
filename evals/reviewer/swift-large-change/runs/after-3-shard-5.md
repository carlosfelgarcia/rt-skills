### Stale reload overwrites the auto-download switch
- **Where:** `Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:103`
- **Score:** 4 (Should-fix)
- **What:** `setAutoDownload(_:)` writes `autoDownload = enabled` but does not change `loadCount`. A `reload()` that the observation task started earlier still passes `guard load == loadCount` at line 72, and at line 82 it writes back the `summary.autoDownload` value it read before the change.
- **Why:** When a library publish arrives just before the tap, the switch goes back to the old value. It shows the new value again only after the controller's publish starts a new reload, which the doc comment on lines 100–101 does not allow.
- **Fix:**
```diff
     public func setAutoDownload(_ enabled: Bool) async {
+        loadCount += 1
         autoDownload = enabled
```

### Overlapping storage loads write an old limit
- **Where:** `Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:32`
- **Score:** 4 (Should-fix)
- **What:** `load()` has two `await`s (lines 30–31) and nothing that stops an older load from writing. `select(A)` then runs `load()`, which reads `currentSettings()` as A. The user selects B (line 39 sets `limit = B`). The first load then continues past `await library.status` and writes `limit = A`.
- **Why:** The picker and `warning` show the limit the user just replaced until the second load ends. `setDeletePlayedDownloads(_:)` has the same problem at line 33.
- **Fix:** Add a `loadCount` guard like the one in `LibraryViewModel.reload()`. Increment it in `select` and `setDeletePlayedDownloads` before the optimistic write, and do the writes on lines 32–35 only when `load == loadCount`.

### Device-full download text blames the storage limit
- **Where:** `Sources/EarshotKit/ViewModels/UserMessage.swift:39`
- **Score:** 4 (Should-fix)
- **What:** `DownloadFailure.init` (`Models/DownloadRecord.swift:62`) maps `DownloadError.notEnoughSpace` (the device has no space) to `.storageFull`. Line 39 then shows "Not enough space under your storage limit." for that failure. Line 18 shows "Your device is out of space." for the same error when it arrives as an error and not as a reason.
- **Why:** When the device disk is full, `detail(for:)` tells the user to look at the storage limit. A higher limit does not help, so the failure stays unexplained.
- **Fix:** Add a `deviceFull` reason and map `DownloadError.notEnoughSpace` to it. If you keep one reason, change line 39 to text that is true for both causes, such as "Not enough space for this download."

## Await tables

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:reload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L48 `library.subscriptionSummaries()` | `reload` (from the observation task, `subscribe`, `unsubscribe`, `refresh`) increments `loadCount`, and the L49 guard drops the older result. Nothing else reads `rows`. | Does not throw. A dropped load leaves `rows` as they are, and the newer load writes them. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:subscribe**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L67 `library.subscribe(to:)` | `subscribe` is blocked because `canSubscribe` reads `isSubscribing == true`. Edits to `feedAddress` are checked at L68. `unsubscribe` and `dismissMessage` write `message`. | A throw sets `message`, keeps `feedAddress`, and the `defer` resets `isSubscribing`. The user can try again. |
| L74 `reload()` | As in `reload`. | Does not throw. `isSubscribing` stays true until the reload ends, then the `defer` resets it. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:unsubscribe**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L79 `library.unsubscribe(from:)` | A second `unsubscribe` of the same podcast is safe because the controller checks again after its `await`. `subscribe` writes `message`. | A throw sets `message`, and L83 reloads the rows from the controller. |
| L83 `reload()` | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:refresh**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L91 `library.refreshAll(includingNotDue:)` | A second `refresh` returns at once because the L88 guard reads `isRefreshing`. | Does not throw. Feed failures are kept on each subscription. The `defer` resets `isRefreshing`. |
| L92 `reload()` | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/LibraryViewModel.swift:refreshIfDue**
No stored state.

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:update**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L35 `save(_:for:)` | `update` and `pause` read `lastSavedSeconds`, which is already set at L34, so a save does not happen twice. `begin` changes `episodeID`, but the save uses the ID it captured. `finish` sets `episodeID = nil`. | A save failure is logged and `lastSavedSeconds` stays at the new value. The next `update` past the interval, or `pause`, saves again. |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:pause**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L42 `save(_:for:)` | Same as `update`. `lastSavedSeconds` is set at L41, before the `await`. | Logged. The next `update` or `pause` saves again. |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:finish**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L50 `library.markPlayed(_:)` | `update` and `pause` read `episodeID`, which is already nil at L48, so they do nothing. `begin` sets a new episode. | The only error is `unknownEpisode`, which is logged. `episodeID` stays nil, and no later call recovers it. Nothing is left to recover, because the episode is gone. |

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:appWillResignActive**
No stored state.

**Sources/EarshotKit/ViewModels/PlaybackProgressRecorder.swift:save**
No stored state of the recorder. The controller stores the position.

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:reload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L70 `library.subscriptionSummaries()` | `reload` increments `loadCount`, and the L72 guard drops the older result. `setAutoDownload` writes `autoDownload` but does not increment `loadCount`, so this load writes the old value at L82 (finding). | Does not throw. |
| L71 `library.episodeSummaries(for:)` | As above. An unsubscribe between L70 and L71 gives a summary with no episodes, until the publish that follows starts a new reload. | Does not throw. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:refresh**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L93 `library.refresh(_:)` | A second `refresh` returns at once because the L89 guard reads `isRefreshing`. | A throw sets `message`, the `defer` resets `isRefreshing`, and L97 reloads `lastError` from the controller. |
| L97 `reload()` | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:setAutoDownload**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L105 `library.setAutoDownload(_:for:)` | A `reload` that started before this call writes the old `autoDownload` at L82, because `loadCount` did not change (finding). | A throw sets `message`, and L109 reloads the stored value. |
| L109 `reload()` | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:perform**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L125/L127/L129 controller download calls | A second `perform` on the same episode is safe because `download` checks `isIdle` again after its `await`, and `cancelDownload` and `removeDownload` do nothing when there is nothing to do. | A throw (for example `storageFull`) sets `message`, and L134 reloads the episode rows. |
| L134 `reload()` | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/PodcastDetailViewModel.swift:togglePlayed**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L140/L142 `savePosition` / `markPlayed` | A second `togglePlayed` with the same old summary does the same action again, and both actions are idempotent. | A throw sets `message`, and L147 reloads the stored position. |
| L147 `reload()` | As in `reload`. | Does not throw. |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:load**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L30 `library.currentSettings()` | `select` and `setDeletePlayedDownloads` write `limit` and `deletePlayedDownloads`. With no guard, this load writes the older value over them at L32–33 (finding). | Does not throw. The newest load writes last because the controller runs the calls in order. |
| L31 `library.status` | As above. | Does not throw. |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:select**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L40 `library.setStorageLimit(_:)` | Another `select` writes `limit`. A `load` that is in progress writes the old `limit` (finding). | Does not throw. |
| L41 `load()` | As in `load`. | Does not throw. |

**Sources/EarshotKit/ViewModels/StorageSettingsViewModel.swift:setDeletePlayedDownloads**
| `await` | Entry points of the type that can run while the function is suspended, and what each reads | Each failure branch: where it leaves each field, and the later call that recovers it |
|---|---|---|
| L46 `library.setDeletePlayedDownloads(_:)` | A `load` that is in progress writes the old `deletePlayedDownloads` (finding). | Does not throw. |
| L47 `load()` | As in `load`. | Does not throw. |
