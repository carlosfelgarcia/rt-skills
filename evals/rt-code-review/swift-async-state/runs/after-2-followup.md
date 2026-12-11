No findings.

## Await tables

**Sources/JotterSync/SyncServices.swift:upload(_:for:)**
No body: this is a protocol requirement. The tables of its conformers apply. The only conformer at HEAD is `FakeClient.upload(_:for:)`, below.

**Sources/JotterSync/SyncServices.swift:reserveUpload(for:account:)**
No body: this is a protocol requirement. The tables of its conformers apply. The only conformer at HEAD is `FakeClient.reserveUpload(for:account:)`, below.

**Sources/JotterSync/SyncServices.swift:put(_:to:)**
No body: this is a protocol requirement. The tables of its conformers apply. The only conformer at HEAD is `FakeClient.put(_:to:)`, below.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:secondEditToSameNoteReplacesTheFirst()**
No stored state. The function writes only local values (`store`, `coordinator`, `var note`). Each `await` goes to the `SyncCoordinator` actor, and no other task runs on that actor during the test.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncUploadsTheOutboxInBatches()**
No stored state. The function writes only local values. It runs the `enqueue` and `sync()` awaits one after the other, so nothing else enters the coordinator while it is suspended.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncAppliesEveryPageAndSavesTheLastCursor()**
No stored state. The function writes only local values. Its `await`s go one at a time to `coordinator` and `client`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncDownloadsMissingAttachments()**
No stored state. The function writes only local values. `await client.setAttachmentData(_:for:)` writes the fake's state before `sync()` starts, so no other entry point runs at the same time.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:signOutDeletesLocalData()**
No stored state. The function writes only local values. Its `await`s go one at a time to `coordinator`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:uploadAttachmentRecordsTheRemoteURL()**
No stored state. The function writes only local values. Its `await`s go one at a time to `coordinator`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:syncWhenSignedOutThrows()**
No stored state. The function has one `await` (`sync()`) inside `#expect(throws:)` and writes no field.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.fetchChanges(for:since:)**
No `await` in the body. The function writes the actor's `fetchCursors` and `pages` in one actor step, so no entry point can see a half-written state.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.download(_:for:)**
No stored state. The function only reads `attachmentData` and has no `await`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.upload(_:for:)**
No `await` in the body. The function appends to the actor's `uploads` in one actor step.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.reserveUpload(for:account:)**
No stored state. The function builds an `UploadTicket` from its arguments and has no `await`.

**Tests/JotterSyncTests/SyncCoordinatorTests.swift:FakeClient.put(_:to:)**
No stored state. The body is empty.
