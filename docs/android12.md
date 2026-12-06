# The Android 12 port

`main` in this fork is upstream [`anomalyco/opencode-android`](https://github.com/anomalyco/opencode-android)
`dev` plus one commit: the app runs on Android 12 (API 31) instead of Android 13 (API 33).
That branch is downstream only. It is **rebased** onto upstream `dev`, never merged into it, and
pushed with `--force-with-lease`; do not open pull requests from it.

## Syncing

```bash
scripts/sync-upstream.sh          # fetch upstream/dev, rebase main, run scripts/check.sh
scripts/sync-upstream.sh --push   # ... and force-push main
```

or by hand:

```bash
git fetch upstream --prune
git rebase upstream/dev
scripts/check.sh
OPENCODE_AVD=OpenCode_API_31 scripts/emu.sh install   # API 31 smoke test
git push --force-with-lease origin main
```

Sync often (weekly, or before cutting an APK): upstream lands 10–20 commits a week, and every
week of drift makes conflicts bigger. `lintDebug` (`NewApi` is an error here) is the net that
catches Android 13 APIs added upstream. A green local build is not proof the app runs on API 31;
boot the `OpenCode_API_31` AVD and open onboarding, a session and Settings before pushing.

## Resolving a rebase

- Prefer upstream's version of a file it rewrote, then re-apply only the guard or fallback.
  Do not reformat or restructure upstream code; keep the diff reviewable.
- Keep new behaviour in new files where possible (`Android12` fallbacks) and put the version
  checks at the call site, so upstream refactors hit one line instead of a whole class.
- `git rerere` is enabled in this clone; earlier resolutions replay automatically.
- `git range-diff upstream/dev@{1} upstream/dev main@{1} main` shows how the port changed.

## What the port changes

| Area | Where | On Android 12 |
| --- | --- | --- |
| Minimum SDK | `build-logic/.../OpenCodePlugins.kt` (`MIN_SDK = 31`) | installs and targets API 31; compile/target stay 37 |
| Activity glyph orb (AGSL) | `feature/session/.../agentactivity/AgentActivityOrb.kt` | same lit cells drawn with Canvas dots |
| Connection card EKG (AGSL) | `feature/settings/.../connection/ConnectionScope.kt` | CPU-lit field as Canvas dots |
| Onboarding resonance field (AGSL) | `feature/settings/.../onboarding/ResonanceField.kt` | CPU-lit needles, no ground or mark shader |
| Call orb (AGSL) | `feature/voice/.../LivingOrbView.kt` | soft pearl disc |
| Agent message reveal (AGSL) | `feature/transcript/.../user/AgentMessageReveal.kt` | fill fade without the shader light |
| Dictation dot scope, signal fields | `DotScopeView.kt`, `CatchUpDriftField.kt`, `SignalField`-era files | nothing (decorative) |
| Predictive back | transcript, composer, media, picker | androidx `BackHandler`, inert without a dispatcher |
| Dictation | `DictationClient.kt` | default recognizer listens itself; `Stop` calls `stopListening` |
| Notifications permission | `SessionNotifications.kt` | system notification setting only |
| Per-app language | `AppLanguageClient.kt`, `SettingsView.kt` | Language row hidden, client inert |
| Receivers / package info | `LiveUpdateSystem.kt`, `LinkPreviewClient.kt`, `AppVersion.kt`, … | `ContextCompat.registerReceiver`, deprecated `getPackageInfo` |
| Haptics | `HapticsClient.kt`, `VoiceHapticEngine.kt` | `VibrationAttributes.Builder`, `vibrate(effect)` |
| Location, URLs, files | `SharedLocation.kt`, `SystemAction.kt`, `ComposerFileImport.kt` | blocking `Geocoder`, `"UTF-8"` overloads, bounded read |
| Emulator AVD | `scripts/emu.sh` (`OPENCODE_AVD`) | test on `OpenCode_API_31` as well as the API 36 AVD |

## Sending fixes upstream

Generic fixes do not belong in this port: `URLDecoder`/`URLEncoder` string overloads,
`InputStream.readNBytes`, the `VibrationAttributes` builder and `Geocoder` listener fallbacks are
useful to any minSdk. Offer them upstream as separate pull requests; every one accepted shrinks
the next rebase. The minSdk change itself is this fork's product decision and stays here.
