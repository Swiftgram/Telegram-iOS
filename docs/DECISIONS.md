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
| The checks job runs on Linux | GitHub had no macOS machine for nine attempts in a row. The build repeats the script tests on macOS. |

## Known limits

- The passcode lock keeps its secret in the app group's keychain. Without the group it probably cannot be set. The
  app still starts: AccountManager catches the error.
- The Bazel cache contains the `api_hash` too, and a pull request's workflow can read the default branch's cache. Do
  not approve workflow runs of other people's pull requests.
- The app still downloads strings and settings from Swiftgram's GitHub repository. No account data is sent.
- Upstream's own workflow `build.yml` publishes a release built with the official app's `api_id`. Do not run it.
- Registration dates and Swiftgram Pro purchases need Swiftgram's API and do not work.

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

New: `Swiftgram/SGAppGroupIdentifier/Sources/ZXCDataContainer*.swift`, `design/icons/`, `ci/zxcgram/`, `.github/workflows/zxcgram-*.yml`.

## Credits

- [gashikov/swiftgram-mod](https://github.com/gashikov/swiftgram-mod): the first login fixes and the fake profile method.
- [mapix3/AyuGram-iOS](https://github.com/mapix3/AyuGram-iOS) (GPL-2.0): the sideload entitlements, the fallback
  container idea and the runner preparation steps.
