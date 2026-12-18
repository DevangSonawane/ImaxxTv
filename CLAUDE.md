# IMAXX TV — project rules

Flutter app (Android + iOS) that must also ship on every TV platform **at the same launch**:
Android TV / Google TV, Fire TV, Samsung Tizen, LG webOS, Apple TV, Roku, VIDAA, JioTele OS.
TV must never lag behind mobile.

## Platform parity — mandatory on every change

The source of truth is [docs/platform-parity.md](docs/platform-parity.md).

Whenever a change adds, removes or changes a **screen, feature, user flow, API call, data model or video/playback behaviour**:

1. **Update the parity matrix (§2) in the same change.** Add a row for a new feature, or update the existing row's status and file paths.
2. **Fill in the "TV notes" column**: what the big-screen version needs (remote/focus navigation, layout, TV-only flows), or `➖ + reason` if it intentionally doesn't ship on TV.
3. **If the change touches the backend contract** (new endpoint, new field), note it. The webOS, tvOS and Roku apps can only use the API, so mock-only data is a parity gap. Record it in §3.
4. **Add a line to the change log (§8).**
5. **Tell the user in your final message** which TV platforms now have pending work because of the change.

Pure refactors, styling tweaks and bug fixes with no behaviour change don't need a matrix update. Say so explicitly when you skip it.

## Where each platform's code lives

| Folder | Platforms |
|---|---|
| `lib/` (phone UI in `lib/screens/`, big-screen UI in `lib/ui/tv/`) | Android, iOS, Android TV, Fire TV (one APK; `lib/ui/tv/tv_platform.dart` picks the UI) |
| `tv/web/` | Samsung Tizen, LG webOS, VIDAA (plain ES5/ES2015 JS, no build step: keep it that way for old TV browsers) |
| `tv/apple/` | Apple TV (SwiftUI). **No signing team.** There is no Apple Developer account yet, so never add a `DEVELOPMENT_TEAM` or sign with any account |
| `tv/roku/` | Roku (BrightScript/SceneGraph) |
| `shared/` | Catalogue + design tokens exported from `lib/` for the non-Flutter TV apps |

When a feature changes, the TV side means **all four** TV codebases. Implement the change in each one, or leave the matrix cell ⬜ with a TV note saying what's missing.
When `lib/data/` or `lib/theme/` changes, re-run `flutter test tool/export_shared_test.dart` and `tool/sync_tv_assets.sh`.
Checks: `flutter test` (includes `test/tv_app_test.dart` remote-navigation tests); the Apple TV simulator build command is in `tv/apple/README.md`.

## Naming

- "TV world" = the long-form content section (`World.tv`, `lib/screens/tv/`), the counterpart of Bites. It is **not** the TV-device app.
- "Big screen" / "TV app" = the app running on a television. Big-screen UI goes in `lib/ui/tv/`, never in `lib/screens/tv/`.

## Code rules that keep TV possible

- Keep logic out of widgets: API calls, auth, models and player state belong in `lib/core/`, and screens only render.
- Never put an action only inside a gesture callback. Call a named function, so a remote key can trigger the same action.
- Don't add new features on `data/mock_data.dart` alone. Plan the API endpoint too.
- Don't use effects that will be slow on low-end TVs (heavy `BackdropFilter` blur, large animated shaders) in shared widgets.
- Every new video feature must state how it works with HLS/DRM (see §4 of the parity doc).
