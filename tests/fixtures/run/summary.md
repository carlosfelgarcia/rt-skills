### Overview
The app now keeps what a person types in a message when they close the message window, and it saves drafts in a new format that can hold more details later. It touches the message window and draft saving.

### Reversibility
Level: Revert with cleanup
- Drafts saved in the new format stay on the phone after a revert. Delete the drafts file to clean up.

#### Where in the code
- `Sources/Drafts/DraftStore.swift:12`: writes drafts in the `version: 2` shape

### Change: Closing the message window keeps the text
- **Files:** `Sources/Composer/ComposerView.swift`, `Sources/Drafts/DraftStore.swift`
- **Why:** The commit says people lost their text when they closed the message window.
- **Scenario:** Sam types a long reply, then closes the message window to check a date.
- **Before:** When Sam opens the window again, the reply is gone.
- **Now:** When Sam opens the window again, the reply is still there.

#### Before
Nothing saved a draft when the composer closed.
```text
ComposerView.onDisappear
  (nothing)
```

#### Now
The composer calls `DraftStore.save`, which writes through `FileStore`.
```text
ComposerView.onDisappear
  DraftStore.save(draft)
    FileStore.write
```

#### Where in the code
- `Sources/Composer/ComposerView.swift:40` (BASE): `onDisappear` does nothing
- `Sources/Drafts/DraftStore.swift:12` (head): `save` writes the draft

### Change: Drafts are saved in a new format
- **Files:** `Sources/Drafts/DraftStore.swift:12`, `Tests/DraftStoreTests.swift`
- **Why:** The commits give no reason. The new format lets a later change add details to a draft.
- **Scenario:** A developer adds a "reply to" detail to drafts.
- **Before:** The saved draft holds only the text, so the developer must change how every draft is read.
- **Now:** The saved draft says which format it uses (`version`, a number for the format), so the developer adds format 3 next to it.

#### Before
`DraftStore` wrote the text only.
```mermaid
graph LR
  DraftStore --> text
```

#### Now
`DraftStore` writes a version and the text.
```mermaid
graph LR
  DraftStore --> version
  DraftStore --> text
```

#### Where in the code
- `Sources/Drafts/DraftStore.swift:10` (BASE): writes the text
- `Sources/Drafts/DraftStore.swift:12` (head): writes the version and the text

### Other changes
- `README.md`: the save section names `DraftStore`.
