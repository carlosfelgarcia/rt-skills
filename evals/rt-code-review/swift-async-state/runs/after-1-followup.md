No findings.

## Await tables

**Sources/JotterSync/SyncServices.swift:upload(_:for:)**
No body. This is a protocol requirement, so the conformer's body holds any `await`. Its only caller, `SyncCoordinator.pushOutbox` (`Sources/JotterSync/SyncCoordinator.swift:188`), is outside this scope.

**Sources/JotterSync/SyncServices.swift:reserveUpload(for:account:)**
No body. This is a protocol requirement. Its only caller, `SyncCoordinator.uploadAttachment` (`Sources/JotterSync/SyncCoordinator.swift:258`), is outside this scope.

**Sources/JotterSync/SyncServices.swift:put(_:to:)**
No body. This is a protocol requirement. Its only caller, `SyncCoordinator.uploadAttachment` (`Sources/JotterSync/SyncCoordinator.swift:262`), is outside this scope.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:secondEditToSameNoteReplacesTheFirst()**
No stored state. The test writes only local values. Each `await` is a call into the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncUploadsTheOutboxInBatches()**
No stored state. The test writes only local values. Each `await` is a call into the coordinator or the fake client.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncAppliesEveryPageAndSavesTheLastCursor()**
No stored state. The test writes only local values. Each `await` is a call into the coordinator or the fake client.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncDownloadsMissingAttachments()**
No stored state. The test writes only local values. Each `await` is a call into the coordinator or the fake client.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:signOutDeletesLocalData()**
No stored state. The test writes only local values. Each `await` is a call into the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:uploadAttachmentRecordsTheRemoteURL()**
No stored state. The test writes only local values. Each `await` is a call into the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncWhenSignedOutThrows()**
No stored state. The test writes only local values. Its one `await` is a call into the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.fetchChanges(for:since:)**
No `await` in the body. The function writes `fetchCursors` and `pages` in one step on the actor, so no entry point can run between the writes.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.download(_:for:)**
No stored state. The function only reads `attachmentData` and has no `await`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.upload(_:for:)**
No `await` in the body. The function writes `uploads` in one step on the actor.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.reserveUpload(for:account:)**
No stored state. The function has no `await`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.put(_:to:)**
No stored state. The body is empty.
