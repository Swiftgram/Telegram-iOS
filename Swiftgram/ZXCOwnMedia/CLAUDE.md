# Own media

Telegram saves what the chat camera takes to Photos, but leaves out everything sent with a timer or for one view. With
the setting on (`ZXCOwnMediaSettings`, per account, off by default) the user's own timed media is kept too. Rules and
the saving order: `Sources/OwnMedia.swift`; tests: `ci/zxcgram/tests/OwnMediaTests.swift`, run by the checks workflow
with plain `swiftc`. Photos, toasts and messages: `Swiftgram/ZXCOwnMediaUI`.

- **Only what the user sent.** Sending paths ask about the user's own files; the message menu goes through
  `canSaveOwnTimedMessage`. Never offer it for a received message: media that others send with a timer stays under
  their timer. Secret chats are left out.
- Sending: `ChatCameraFlow.swift` (camera, also in a story reply), `MediaPickerScreen.swift` (edited gallery photos, if
  Telegram's "Save Edited Photos" is on), `ChatControllerMediaRecording.swift` (round videos), `LegacyCamera.swift`
  and `TGCameraController.m` (the old camera, which reports no errors).
- By hand, while the file is on the device: `ChatInterfaceStateContextMenus.swift`. Voice messages go to Files.
- A batch without a timer goes Telegram's own way. With a timer one file is saved: the edited copy, or the original if
  Telegram makes no copy (only cropped, animated stickers, any video).
- Adding to Photos works with limited access. Telegram's own path needs full access.
