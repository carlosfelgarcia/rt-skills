No findings.

## Await tables

**Sources/JotterSync/SyncServices.swift:upload(_:for:)**
No body. This is a protocol requirement, so the await table belongs to each conformer.

**Sources/JotterSync/SyncServices.swift:reserveUpload(for:account:)**
No body. This is a protocol requirement, so the await table belongs to each conformer.

**Sources/JotterSync/SyncServices.swift:put(_:to:)**
No body. This is a protocol requirement, so the await table belongs to each conformer.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:secondEditToSameNoteReplacesTheFirst()**
No stored state. It writes only local values and calls the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncUploadsTheOutboxInBatches()**
No stored state. It writes only local values and calls the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncAppliesEveryPageAndSavesTheLastCursor()**
No stored state. It writes only local values and calls the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncDownloadsMissingAttachments()**
No stored state. It writes only local values and calls the client and the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:signOutDeletesLocalData()**
No stored state. It writes only local values and calls the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:uploadAttachmentRecordsTheRemoteURL()**
No stored state. It writes only local values and calls the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncWhenSignedOutThrows()**
No stored state. It writes only local values and calls the coordinator.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.fetchChanges(for:since:)**
No `await`. It writes `fetchCursors` and `pages`, but it has no suspension point, so no other actor entry point can run while it is half done.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.download(_:for:)**
No stored state. It only reads `attachmentData`, and it has no `await`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.upload(_:for:)**
No `await`. It writes `uploads`, but it has no suspension point.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.reserveUpload(for:account:)**
No stored state. It returns a new `UploadTicket`, and it has no `await`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.put(_:to:)**
No stored state. The body is empty.
