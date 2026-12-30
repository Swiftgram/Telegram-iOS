# Ghost mode

Why it is built this way, the table of calls and the limits: `docs/DECISIONS.md`, "Stage 2".

- `Sources/GhostSettings.swift`, `GhostReads.swift`, `GhostChats.swift` (a chat's own mode, the timer): the decisions, pure Swift without imports. Tests:
  `ci/zxcgram/tests/GhostTests.swift`, run by the checks workflow with plain `swiftc`. Change a rule there first.
- `Sources/GhostStore.swift`: `ZXCGhost.shared`, the switches in UserDefaults, one set for all accounts. It is linked
  into TelegramCoreFramework only, so TelegramCore and the UI share the instance.
- `TelegramCore/`: compiled into TelegramCore (a filegroup in its BUILD). Every hook marked `zxcgram` there calls it.
- `Swiftgram/ZXCGhostUI`: the chat list's button, its long-press menu and the chat's menu item. The settings rows are in `Swiftgram/SGSettingsUI`.

Rules:

- **A hook that knows its chat asks `current(for:)`**, never `current`. Online and "go offline after sending" are one for the
  account.
- **Both read paths.** The old one is the default (`SynchronizePeerReadState.swift`, `PendingThreadReads.swift`); the
  server can switch an account to the Lean core (`Core/SyncCoreReadStateExecutors.swift`). A change to one needs the other.
- **A withheld read must settle its operation** with the full local state, as if it had been sent. Anything else makes
  the queue ask again without end.
- **Nothing withheld may leave by itself.** `GhostReads` keeps it withheld with the mode off; only a read of newer
  messages, "Mark as Read" or a reply (if chosen) sends it.
- **One-time and self-destructing media always reports that it was opened** (`hidesPlayback`). Never loosen this.
- After merging upstream, search TelegramCore for new callers of `readHistory`, `readDiscussion`, `readSavedHistory`,
  `readEncryptedHistory`, `readMessageContents`, `readStories`, `incrementStoryViews`, `setTyping`,
  `setEncryptedTyping` and `updateStatus`.
