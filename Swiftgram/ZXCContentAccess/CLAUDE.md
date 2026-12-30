# Content access

One answer to "may this content be copied, forwarded, saved, shared or captured", with the reason. Pure Swift without
imports. Tests: `ci/zxcgram/tests/ContentAccessTests.swift`, run by the checks workflow with plain `swiftc`.

- `Sources/ContentFacts.swift`: what the client knows. `ContentAccess.swift`: the actions, the reasons, whose limit each
  one is (`ContentOrigin`: the user, the owner, Telegram) and the decision. `AutosaveRule.swift`: saving without a tap.
- **Nothing in the app calls it yet.** Until a stage connects it, Telegram's own checks decide everything.

Rules:

- **A fact can only forbid.** Never add one that allows, nor a setting that skips a reason. The tests go through every
  combination.
- **It is added to Telegram's checks and never replaces one.** `.allowed` means only that nothing known forbids it.
- **`.unknown` is not a permission.** Autosave treats it as a refusal; a menu keeps Telegram's own behavior.
- **`peer` and `me` stay nil until the private chat's data is loaded.** Do not pass false instead: the reason is lost.
- Telegram lets the login code chat's text be selected and copied. That exception stays in its own lines, not here.
