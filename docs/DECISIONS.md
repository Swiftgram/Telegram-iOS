# zxcgram decisions

zxcgram is a fork of [Swiftgram](https://github.com/Swiftgram/Telegram-iOS), based on `ce4d535` (13.5.1).
Changes to upstream files are marked `MARK: zxcgram`.

## Branches

- `master` follows Swiftgram and `upstream-base` marks the commit we are based on. Neither gets our commits.
- One branch per stage: `stage-0`, `stage-1`, and so on.

## Stage 0: a build that can be sideloaded

| Decision | Why |
|---|---|
| Bundle id `app.zxcgram.ios` from the first build | Changing it later installs a second app without the login. |
| No app extensions | A free Apple ID spends an App ID on each one. `Make.py build` has no `--disableExtensions` (only `generateProject` has it), so the workflow sets the Bazel flag in `.bazelrc`. |
| The fake profile is generated in CI | The bundled profiles are for `ph.telegra.Telegraph` and expired on 2026-10-30. |
| The IPA is signed ad hoc with the app group only | Installers read the group from the entitlements. The others need a paid account. |
| Without an app group the data lives in `Application Support/zxcgram-container` | Upstream stops at launch with "Error 2". A location that already has data wins, so signing the app differently keeps the login. |
| The IPA artifact is encrypted | Artifacts of a public repository are public, and the binary contains the `api_hash`. |
| Swiftgram's API and bot are switched off (`ZXC_SWIFTGRAM_SERVICES_ENABLED`) | Upstream sends them a token tied to the account at every launch. |
| `is_appstore_build` is `true` | It selects the public build's behaviour, not a distribution channel. |

Confirmed on 2026-12-29 on an iPhone with iOS 27.2.1, installed with Sideloadly: launch, login, chats, sending, photos,
and the login after a restart of the app and of the phone.

## Stage 1: the brand

| Decision | Why |
|---|---|
| The main icon is an app icon set (`ZXCAppIcon.xcassets`), not an Icon Composer file | It is a finished picture with its own light; Liquid Glass layers would only blur it. |
| Swiftgram's alternate icons are not shipped | They show its logo. The files stay, so that upstream merges do not conflict. |
| "Swiftgram" is replaced when a string is read | The app also downloads these strings from Swiftgram's repository. |
| The URL scheme `zxcgram` replaces `sg` | `sg` belongs to Swiftgram. Stage 0 set the scheme in the configuration but did not register it. |
| The icons are original drawings (`design/icons`) | The demon is inspired by fan art of a game character; the picture itself is not used. |
| The badge at the top of the screen says ZXCGRAM on a black and red gradient (`design/badge/make.py` draws it) | It said SWIFTGRAM. The same 279x66 size, so no code changes. |
| The checks job runs on Linux | GitHub had no macOS machine for nine attempts in a row. The build repeats the script tests on macOS. |

Confirmed on 2026-12-29 on the same iPhone, with monospace and the reading font. Bold and italic, added later, were confirmed the same day (build 100003).

### Text settings (asked for during stage 1)

All are off by default, in the zxcgram settings under "Text". The code is in `Swiftgram/ZXCText`.

| Decision | Why |
|---|---|
| "Send in Monospace", "Bold" and "Italic" are built in, not plugins | There are no plugins before stage 3. They can become one then. |
| It is applied in `ChatController.transformEnqueueMessages` | Text, captions and scheduled messages of a chat pass there. Edits, story replies and the share sheet do not, and keep their formatting. |
| Monospace leaves links, mentions, bold text and so on alone | Telegram does not combine monospace with other formatting; a link would stop working. |
| Bold and italic combine with each other and with everything but monospace | So switching monospace on switches them off, and the other way round. |
| The reading font is Correction Tape 1.01 by GGBotNet, unmodified | SIL OFL 1.1: it may be bundled with its license; a modified font would need another name. |
| Bold stays in the system font, italic is slanted | The font has a single style. Messages sent in bold are therefore not shown in Correction Tape. |
| The font needs a restart and covers message text only | Chats keep prepared fonts. Rich messages, polls, quotes and the News feed's rich posts have fonts of their own. |

## Stage 2: the ghost mode

Written on 2026-12-29, confirmed by the user on the same iPhone on 2026-12-30 (run 5). Code: `Swiftgram/ZXCGhost` (its `CLAUDE.md` has the
rules for changing it) and `Swiftgram/ZXCGhostUI`. Everything is off by default. The Telegram API Terms (1.4) forbid it.

### Which path is active

Reads have two paths. The old one is the default; the server key `ios_lean_sync_core` switches an account to the Lean
core. Both are covered. Typing, online and stories have one path each.

### Calls

| Call | What the other side sees | Hidden |
|---|---|---|
| `messages.readHistory`, `channels.readHistory` | Two check marks | Yes, both paths |
| `messages.readDiscussion`, `messages.readSavedHistory` | Read topics, comments, channel direct messages | Yes, both paths |
| `messages.readEncryptedHistory` | Two check marks in a secret chat | Yes, both paths |
| `messages.readMessageContents`, `channels.readMessageContents` for a voice or video message | It was played | Yes, with reads |
| The same for one-time and self-destructing media | It was opened | **No, on purpose** |
| The same for a mention or a reaction | Nothing: it clears your own counter | No |
| `readMessagesContent` in a secret chat | It was played; the timer starts | Only for messages without a timer |
| `messages.readMessageContents` for a live location | It was seen | Yes, with reads |
| `account.updateStatus(offline: false)` | "Online" | Yes |
| `messages.setTyping`, `messages.setEncryptedTyping` | Typing, recording, uploading, choosing a sticker | Yes |
| The same while speaking in a group call | The speaking indicator | No: the call shows you anyway |
| `messages.setTyping` that stops a bot's answer | The bot stops writing | No: you press the button |
| `stories.readStories`, `stories.incrementStoryViews` | You in the list of viewers | Yes |
| `messages.markDialogUnread` | Nothing | No |
| `messages.getMessagesViews` | A channel post's view count, without a name | No |
| Messages, reactions, calls, poll votes, joining a group | You are active | No, and the settings say so |

### Decisions

| Decision | Why |
|---|---|
| A withheld read finishes its operation as if it had been sent | The chat is read here, and neither path repeats the push or the validation. |
| Withheld reads are stored per chat and topic, and stay withheld when the mode is turned off | Otherwise the next synchronization would send them without the user's action. |
| With the mode off, reading newer messages sends the read | It is the user's own action. Telegram has a single mark, so the earlier messages become read too. |
| "Mark as Read" in the chat's and the topic's menu, and the swipe, send the read even in the ghost mode | An explicit action. The permission is stored until the server has the read, so a restart does not lose it. |
| Story views are dropped, not stored | Nothing to send later. A story's ring may come back after the mode is turned off. |
| "Mark Read When Replying" reads the chat, but in a forum only the topic | The reply is visible only there. |
| The main switch turns on the four hiding switches when none was chosen | One tap in the chat list has to do something. |
| The switches are the same for all accounts | One indicator in the chat list. |

### Limits

- A chat that the server still counts as unread stays unread on your other devices.
- A mention in a voice message: the mention's counter may come back from the server, since clearing it would also tell
  that the message was played.
- "Go Offline After Sending" without "Hide Online" lasts until the app reports "online" again, within 30 seconds.
- Telegram itself may show a user online for a moment after a message, a reaction or a call.
- A channel's unread mark ("Mark as Unread") is sent as usual: only your own devices see it.

## Known limits

- The passcode lock keeps its secret in the app group's keychain. Without the group it probably cannot be set. The
  app still starts: AccountManager catches the error.
- The Bazel cache contains the `api_hash` too, and a pull request's workflow can read the default branch's cache. Do
  not approve workflow runs of other people's pull requests.
- The app still downloads strings and settings from Swiftgram's GitHub repository. No account data is sent.
- Upstream's own workflow `build.yml` publishes a release built with the official app's `api_id`. Do not run it.
- Registration dates and Swiftgram Pro purchases need Swiftgram's API and do not work. The Swiftgram Pro row is
  removed from the settings.

## Deleted messages

Built on 2026-12-30 (run 6) and confirmed on the device. The rule is `Swiftgram/ZXCDeletedMessages/TelegramCore/ZXCDeletedMessageRule.swift`,
tested by the checks job. Written from scratch; no AyuGram code is used.

| Decision | Why |
|---|---|
| The message stays in its place in the database with `ZXCDeletedMessageAttribute` | It keeps its media, reply and position, and needs no second storage or screen. |
| Every place where TelegramCore learns that the server lost a message asks `zxcKeepDeletedMessages` | Updates, the history validation, the confirmation of history fills and the account reset would each remove a kept message otherwise. |
| A kept message in a channel gets the channel's current pts | The history validation would ask about it without end. |
| Kept messages are not reported as deleted | Players and notifications would act as if they were gone. |
| Off by default; a separate switch for bots | Bots delete their menus all the time. |
| Turning the setting off keeps what was kept | Only the user removes it, by hand, without a request to the server. |
| One-time and self-destructing messages, chats with auto-delete and secret chats are never kept | The sender chose the timer in advance. **Never loosen this.** |
| Forwarding, replying and pinning are not in a kept message's menu | The server no longer has it. |

Limits:

- The server does not say who deleted a message, so one deleted from your other device is kept too.
- Only what this device stored before the deletion can be kept, and media only if it was downloaded.
- An answer that was on its way during the deletion can overwrite the mark until the chat is checked again.
- A chat's media counters may count a kept message.
- "Clear history" and deleting the chat on this device remove the kept messages with the rest.

After merging upstream, search TelegramCore for new callers of `_internal_deleteMessages` and `transaction.deleteMessages`
that act on the server's word.

## Chat cards and the author's badge

Built on 2026-12-30 (run 6) and confirmed on the device; the badge in profile v2 came with IPA 7, confirmed too.

- Cards are on by default; the setting is "Chats as Cards" and needs a restart. A row's side insets grow by the card's
  margin (`zxcCardParams`), so the content, the swipe highlight and the card share one frame. The stored layout
  parameters stay the list's own, or a relayout would add the margin twice.
- The author's badge is drawn for one user id built into the app (`Swiftgram/ZXCBadge`). Nothing is requested or sent,
  other clients do not show it, and Telegram's own verified flag is not touched. Profile v2 has a header of its own and
  takes the badge as `ProfileBadge.zxc`. A tap on it in a profile says whose badge it is.

## Edit history, ghost menu, hidden chats

Written on 2026-12-30 on branch `stage-2-unique`. Built as IPA 7, confirmed on the iPhone.

- **Edit history** (`Swiftgram/ZXCEditHistory`), off by default. `zxcRecordingEdit` puts the replaced text into
  `ZXCEditHistoryAttribute`, in the message itself, so it goes when the message goes. `mergeMessageAttributes` carries it
  through every later update. Only text is kept, at most 50 versions. Not kept: messages with a timer (what was stored is
  dropped too), secret chats, bots' messages, rich-text messages (their text is empty), replaced media.
- **Ghost menu**: a long press on the ghost. An image button in the header had no menu, so `NavigationButtonComponent` got a
  long press for `contextAction`. The timer is a wall-clock deadline in UserDefaults, checked at launch and by a timer. Its
  end turns the mode off like the switch does: withheld reads stay withheld.
- **Ghost per chat**: as in the settings, always, never. It covers reads, typing and stories. Telegram has one online
  status for the account, so a chat cannot change it.
- **Hidden chats** (`Swiftgram/ZXCHiddenChats`): a filter on this device, nothing is encrypted. A hidden chat leaves both
  chat lists, the archive row, the search and the in-app banner; opening it from anywhere asks for Face ID or the passcode
  once until the app goes to the background, which also closes it. Still visible: the folder and app badge counters, the
  Contacts tab, system notifications, widgets, the share sheet's list, other devices.
- **Messages with a timer and one-time media are not kept**, although AyuGram does it. The sender chose that they disappear.

## Spotify

Written on 2026-12-30 on branch `stage-2-unique`. Built as IPA 7, confirmed on the iPhone.

- `Swiftgram/ZXCSpotify` asks Spotify's Web API what plays now, every 20 s while the app is open. iOS does not tell an app
  what another app plays. Yandex Music has no official API, so it is left out.
- **Everybody uses their own Client ID**, entered in the settings: Spotify allows five users per ID, and the owner needs
  Premium. The sign-in is PKCE, so there is no secret. The only scope is `user-read-currently-playing`. The refresh token
  is in the keychain of this device. It ends 180 days after the sign-in.
- The Redirect URI is `zxcgram://spotify`. `ASWebAuthenticationSession` catches it, so the app's own link handling is not
  involved.
- **The card** (`ZXCSpotifyCardView`: cover, name, artist, progress) is the first one in the user's own profile, the old and
  the new. Telegram does not know about it and we have no server, so only the user sees it. The cover is not cropped and a
  tap opens the track in Spotify, as Spotify's design rules ask. Requests come sooner when a track is about to end.
- **Others can see the track only in the "About" text**. It is off until turned on, for
  one account. The user's text is stored before the first change and comes back on a pause, on leaving the app, on turning
  it off and in the ghost mode (`AboutPlan`, tested). A text the user wrote meanwhile is never overwritten by the old one.
- At most one new track a minute, or Telegram answers with a flood wait.
- Limits: if the app is killed or loses the network, the track stays until the next launch. After a switch to another
  account it may stay until the first one is opened again.

## Content access rules

Written on 2026-12-31 on branch `stage-4-content-rules`. The app does not use them yet.

- `Swiftgram/ZXCContentAccess` holds one table: which limit forbids which action. Telegram repeats these checks in
  51 places, and some of them leave a limit out. Later stages add the common answer to those places.
- **Whose limit it is** is part of the answer: the user's own switch, the owner's (the other side, the group, the channel,
  the sender's timer) or Telegram's (the server's mark on a message, secret chats, paid media, the login code chat).
- **Nothing in it can allow.** It is only ever added to Telegram's checks, and the server decides on its own.
- A secret chat does not forbid saving and sharing by hand, because Telegram allows both from the gallery.
  Forwarding, autosave and screenshots are forbidden, as now.
- Telegram's exception for copying from the login code chat stays in its own lines: here it would be a permission.
- `ci/zxcgram/tests/test_hooks.py` lists our calls in Telegram's files, so a merge with upstream cannot drop one unseen.

## Working on Windows

The repository has 26 symlinks. Without Developer Mode they are left out of the working copy by
`.git/info/sparse-checkout`; in git they stay symlinks. Never commit them as regular files.

## Changed upstream files

| File | Change |
|---|---|
| `submodules/TelegramUI/Sources/AppDelegate.swift` | Data container; no shared container for background sessions without the app group; the data folder is created before the database key |
| `submodules/TelegramCore/Sources/Authorization.swift` | 60 s timeout for the login code request |
| `submodules/TelegramCore/Sources/Network/Network.swift` | A failed reCAPTCHA check answers with a timeout |
| `Swiftgram/SGLogging`, `Swiftgram/SGDBReset` | Data container |
| `Swiftgram/SGConfig`, `Swiftgram/SGAPIToken`, `Swiftgram/SGIQTP` | Swiftgram services switched off |
| `Telegram/BUILD`, `Telegram/Telegram-iOS/*.lproj/InfoPlist.strings` | Name, URL scheme, icons, permission texts |
| `ThemeSettingsAppIconItem.swift`, `AppDelegate.swift` | List of icons |
| `Swiftgram/SGSettingsUI`, `Swiftgram/SGStrings` | "About" section, name, menu icons |
| `SGPeerInfoRows`, `SGTelegramUIExtensions`, `SettingsRowViews.swift`, `WebBrowserSettingsController.swift`, `PlatformRestrictionMatching.swift`, `PeerUtils.swift`, `SGChatMediaEditorTelescope.swift`, `TGMediaPickerGalleryVideoItemView.m` | Name; `zxcgram://` links |
| `ChatController.swift` | Text style for outgoing messages |
| `SynchronizePeerReadState.swift`, `PendingThreadReads.swift`, `SyncCoreReadStateExecutors.swift` | Ghost mode: reads |
| `ApplyMaxReadIndexInteractively.swift` | Ghost mode: "Mark as Read" sends |
| `ReplyThreadHistory.swift` | Ghost mode: no unread count from the server for a hidden read |
| `MarkMessageContentAsConsumedInteractively.swift`, `AccountViewTracker.swift` | Ghost mode: played messages, live locations |
| `Account.swift`, `ManagedLocalInputActivities.swift` | Ghost mode: online, typing |
| `ManagedSynchronizeViewStoriesOperations.swift`, `Stories.swift`, `StoryListContext.swift` | Ghost mode: stories |
| `PendingMessageManager.swift`, `ManagedSecretChatOutgoingOperations.swift` | Ghost mode: after sending |
| `ChatContextMenus.swift`, `ChatListController.swift`, `ChatListV2HeaderModel.swift` | Ghost mode: menu item, button |
| `TelegramCore`, `ChatListUI`, `ChatListV2Screen` (`BUILD`) | Ghost mode: dependencies |
| `StateReplay+Messages.swift`, `StoredMessageConfirmation.swift`, `HistoryViewStateValidation.swift`, `DeleteMessagesInteractively.swift`, `AccountManager.swift`, `NotificationService.swift` | Deleted messages: keeping |
| `StringForMessageTimestampStatus.swift`, `ChatInterfaceStateContextMenus.swift` | Deleted messages: mark, menu |
| `ChatListItem.swift`, `ChatListNode.swift`, `ChatListV2PageData.swift` | Chats as cards |
| `ChatListItem.swift`, `ContactsPeerItem.swift`, `ChatTitleView`, `PeerInfoHeaderNode.swift`, `ChatMessageBubbleItemNode.swift`, `ProfileContent.swift`, `ProfileSnapshotAdapter.swift`, `ProfileHeaderView.swift` | The author's badge |
| `ServerMessageMerge.swift`, `HistoryViewStateValidation.swift`, `SyncCore_StandaloneAccountTransaction.swift`, `AccountManager.swift`, `ChatInterfaceStateContextMenus.swift` | Edit history |
| `ApplicationContext.swift`, `AppDelegate.swift` | Spotify: start, time in the background to bring the text back |
| `ProfileScreenComponent.swift`, `PeerInfoProfileItems.swift`, `PeerInfoScreen.swift` | The Spotify card in the user's own profile |
| `NavigationButtonComponent.swift` | A long press on an image button |
| `ChatListNodeEntries.swift`, `ChatListNode.swift`, `ChatListV2PageData.swift`, `ChatListSearchListPaneNode.swift`, `ChatContextMenus.swift`, `NavigateToChatController.swift`, `ApplicationContext.swift` | Hidden chats |
| `ChatCameraFlow.swift`, `ChatControllerMediaRecording.swift`, `ChatInterfaceStateContextMenus.swift`, `MediaPickerScreen.swift`, `LegacyCamera.swift`, `TGCameraController.h/.m`, `ChatMediaSend` (`ChatMediaSendPlan.swift`, `ChatMediaSendRender.swift`, `MediaPickerChatMediaSendMapping.swift`, a test), their `BUILD` | Own media with a timer saved to Photos |
| `ChatPresentationData.swift`, `Swiftgram/SGSimpleSettings` | Reading font, the text settings |

New: `Swiftgram/SGAppGroupIdentifier/Sources/ZXCDataContainer*.swift`, `Swiftgram/ZXCText/`, `Swiftgram/ZXCGhost/`, `Swiftgram/ZXCGhostUI/`, `ZXCCorrectionTapeFont.swift`, `design/icons/`, `design/badge/`, `design/chat-list/`, `Swiftgram/ZXCDeletedMessages/`, `Swiftgram/ZXCChatCards/`, `Swiftgram/ZXCBadge/`, `Swiftgram/ZXCEditHistory/`, `Swiftgram/ZXCHiddenChats/`, `Swiftgram/ZXCHiddenChatsUI/`, `Swiftgram/ZXCSpotify/`, `Swiftgram/ZXCOwnMedia/`, `Swiftgram/ZXCOwnMediaUI/`, `ci/zxcgram/`, `.github/workflows/zxcgram-*.yml`.

## Credits

- [gashikov/swiftgram-mod](https://github.com/gashikov/swiftgram-mod): the first login fixes and the fake profile method.
- [mapix3/AyuGram-iOS](https://github.com/mapix3/AyuGram-iOS) (GPL-2.0): the sideload entitlements, the fallback
  container idea and the runner preparation steps.
