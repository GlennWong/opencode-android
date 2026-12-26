# The Android 12 port

`main` in this fork is the `android/` tree from upstream
[`anomalyco/opencode-mobile`](https://github.com/anomalyco/opencode-mobile) `dev` plus this
port's commits: the app runs on Android 12 (API 31) instead of Android 13 (API 33). The upstream
Android app moved there from `anomalyco/opencode-android` in December 2026.

This branch is downstream only. It imports the official tree, reapplies the Android 12 patch with
a three-way apply, and pushes with `--force-with-lease`; do not open pull requests from it.

## Syncing

```bash
scripts/sync-upstream.sh          # import mobile/android, reapply the port, run the checks
scripts/sync-upstream.sh --push   # ... and force-push main
```

The script reads the official `opencode-mobile/dev` commit through GitHub's tarball endpoint. It
does not fetch the whole mobile monorepo (which is large and can fail on a partial connection).
For a manual sync, import only `opencode-mobile/android/`, then apply the diff from the previous
`chore(sync): import the latest Android tree from opencode-mobile` commit to the Android 12 port,
run the checks below, and push with `--force-with-lease`.

```bash
scripts/check.sh
scripts/api31-audit.sh
OPENCODE_AVD=OpenCode_API_31 scripts/emu.sh install   # API 31 smoke test
git push --force-with-lease origin main
```

Sync often (weekly, or before cutting an APK): upstream lands 10–20 commits a week, and every
week of drift makes conflicts bigger. `lintDebug` (`NewApi` is an error here) catches Android 13
APIs added upstream, and `scripts/api31-audit.sh` catches the ones lint cannot see: those behind
this port's own `@SuppressLint("NewApi")`.

A green build is not proof the app runs on API 31. Boot the `OpenCode_API_31` AVD and walk
onboarding, a session and **every Settings page** before pushing. Settings needs a server: run
`opencode serve --hostname 0.0.0.0 --port 4096` on this Mac, `opencode pair --url
http://10.0.2.2:4096`, and add that address plus the server password in Add Server Manually. That
walk is what caught the `BitmapShader.setFilterMode` crash below; onboarding alone never reaches
the connection card.

## The suppression trap

`@SuppressLint("NewApi")` is how a class that keeps upstream's Android 13 shader can still ship
fallbacks for it. Lint then treats the whole class as checked, including whatever upstream adds to
it next: `BitmapShader.setFilterMode` (API 33) landed in `ConnectionScopeRenderer.prepareGrid`, sat
inside the suppression, compiled, passed lint, and crashed Settings on Android 12 with
`NoSuchMethodError`.

So: suppress as narrowly as possible (the property or the method, never the class, unless the whole
class is Android 13-only), guard the call at runtime, and run `scripts/api31-audit.sh` after every
rebase. It strips the suppressions, lints, and fails on anything they were hiding. Four files are
exempt because the object is only constructed on Android 13+ (`make()` returns null before it);
that list is the audit's only allowance — add to it only with the same proof.

## Resolving an upstream import

- Prefer upstream's version of a file it rewrote, then re-apply only the guard or fallback.
  Do not reformat or restructure upstream code; keep the diff reviewable.
- Keep new behaviour in new files where possible (`Android12` fallbacks) and put the version
  checks at the call site, so upstream refactors hit one line instead of a whole class.
- `git rerere` is enabled in this clone; earlier resolutions replay automatically.
- `git diff <previous-import>..HEAD` shows the port that will be reapplied; the import commit is
  named `chore(sync): import the latest Android tree from opencode-mobile`.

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
| Hidden Android 13 APIs | `scripts/api31-audit.sh` | lints with the port's suppressions removed |
| Settings connection field | `feature/settings/.../connection/ConnectionScope.kt` | builds no `BitmapShader` (API 33 `filterMode`) and draws Canvas dots |

## Sending fixes upstream

Generic fixes do not belong in this port: `URLDecoder`/`URLEncoder` string overloads,
`InputStream.readNBytes`, the `VibrationAttributes` builder and `Geocoder` listener fallbacks are
useful to any minSdk. Offer them upstream as separate pull requests; every one accepted shrinks
the next import. The minSdk change itself is this fork's product decision and stays here.
