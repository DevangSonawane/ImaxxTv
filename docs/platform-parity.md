# IMAXX — Platform Parity Tracker

> **Rule:** no feature is "done" until every platform column below is either ✅ or ➖ (with a reason).
> Every change to a screen, feature, API call or data model **must update this file in the same commit / PR**.
> Goal: phones and every TV platform launch together — TV never lags behind.

Last reviewed: 2026-12-18

---

## 0. Naming — read this first

The app has a content section called **"TV"** (`World.tv`, `lib/screens/tv/tv_home_screen.dart`) — the long-form world, as opposed to **Bites**.
That is **not** the TV *device* app. To avoid confusion:

| Word | Means |
|---|---|
| **TV world** | The long-form content section (vs Bites) — exists on every device |
| **Big screen** / **TV app** | The app running on a television (Android TV, Samsung, LG, Apple TV…) |
| **Mobile** | Android + iOS phones/tablets |

Code for the big-screen UI goes under `lib/ui/tv/`, never under `lib/screens/tv/`.

---

## 1. Platforms in scope (all launching with mobile)

| ID | Platform | Devices | Tech | Code | Store / certification | Status |
|---|---|---|---|---|---|---|
| `AND` | Android | Phones, tablets | Flutter | `lib/` (phone UI) | Google Play | 🟡 in progress |
| `IOS` | iOS | iPhone, iPad | Flutter | `lib/` (phone UI) | App Store | ⬜ `ios/` folder not created yet; no Apple Developer account yet |
| `ATV` | Android TV / Google TV | Sony, TCL, Xiaomi, Philips, OnePlus, Shield, Chromecast | Flutter — same APK, big-screen UI layer | `lib/ui/tv/` | Google Play (TV review) | 🟡 v1 screens built, APK builds, remote tests pass; not run on a real TV yet |
| `FTV` | Fire TV | Fire Stick, Fire TV Edition sets | Flutter — same APK as ATV | `lib/ui/tv/` | Amazon Appstore | 🟡 same build as ATV; not run on a Fire TV yet |
| `TIZ` | Samsung Tizen | Samsung smart TVs | Web TV app (plain HTML/JS) | `tv/web/` (+ `tv/web/tizen/`) | Samsung Seller Office | 🟡 v1 screens built, tested in a browser; needs Tizen Studio + Samsung certificate to package |
| `WOS` | LG webOS | LG smart TVs | Web TV app | `tv/web/` (+ `tv/web/webos/`) | LG Seller Lounge | 🟡 same as Tizen; needs webOS CLI to package |
| `TVOS` | Apple TV | Apple TV box | Native SwiftUI (Flutter has no official tvOS support) | `tv/apple/` | App Store (tvOS) | 🟡 v1 screens built, compiles for simulator (unsigned); not run — no tvOS simulator runtime installed; no Apple account yet |
| `ROKU` | Roku | Roku sticks / Roku TVs | BrightScript + SceneGraph | `tv/roku/` | Roku Channel Store | 🟡 v1 screens written, zip builds; **not compiled/run yet** (no device / compiler) |
| `VDA` | VIDAA | Hisense, Vu | Web TV app, hosted | `tv/web/` (+ `tv/web/vidaa/`) | VIDAA partner portal | 🟡 same as Tizen; needs hosting + partner registration |
| `JIO` | JioTele OS | Jio set-top boxes / TVs | ❓ check Jio partner requirements (Android TV APK or web app) | ❓ | Jio partner program | ⬜ |

**Launch risk:** store certification for Samsung, LG, Roku, VIDAA and Jio can take weeks and usually needs a partner/seller account first.
→ Open every developer account **now**, even before the apps exist (see §6).

**Codebases (4, all in this repo):**

| Folder | Serves | Build / run |
|---|---|---|
| `lib/` (`lib/ui/tv/` for big screen) | Android, iOS, Android TV, Fire TV | `flutter run` · force TV UI anywhere: `flutter run --dart-define=BIG_SCREEN=true` |
| `tv/web/` | Samsung, LG, VIDAA | `tv/web/README.md` |
| `tv/apple/` | Apple TV | `tv/apple/README.md` |
| `tv/roku/` | Roku | `tv/roku/README.md` |

Shared between them: `shared/catalog.json` + `shared/design-tokens.json`, generated from the Flutter data by
`flutter test tool/export_shared_test.dart`, then copied into each TV app by `tool/sync_tv_assets.sh`.
**Until the API serves the catalogue, any change to `lib/data/` must be re-exported** so all TVs show the same content.
All apps will talk to the **same backend API** — the API is the single source of truth, so features should live in the backend wherever possible.

Legend: ✅ done · 🟡 in progress · ⬜ not started · ➖ not on this platform (reason required) · ❓ decision needed

---

## 2. Feature parity matrix

One row per feature. When you add or change a feature on mobile, update its row (or add one) and fill **TV notes** with what the big-screen version needs.

| # | Feature | Mobile code | AND/IOS | ATV/FTV | TIZ | WOS/VDA | TVOS | ROKU | TV notes |
|---|---|---|---|---|---|---|---|---|---|
| F1 | Splash | `screens/splash_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Landscape 1920×1080 splash; store-specific launch images |
| F2 | Welcome / onboarding | `screens/auth/welcome_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Primary CTA = "Sign in with phone (code/QR)" |
| F3 | Sign in (password) | `screens/auth/sign_in_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Fallback only — remote typing is painful; on-screen keyboard |
| F4 | Sign up | `screens/auth/sign_up_screen.dart` | 🟡 | ➖ | ➖ | ➖ | ➖ | ➖ | TV: "sign up on your phone" + QR. Apple/Roku stores may require in-app sign-up if selling subscriptions — ❓ check |
| F5 | OTP email login | `screens/auth/otp_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Large digit boxes, number keys on remote |
| F6 | Google sign-in | `session.signInWithGoogle` | 🟡 | ❓ | ➖ | ➖ | ➖ | ➖ | Use code/QR login on TVs instead |
| F7 | Forgot password / recovery | `screens/auth/forgot_password_screen.dart` | 🟡 | ➖ | ➖ | ➖ | ➖ | ➖ | TV: "reset on your phone" message |
| F8 | **TV code login — TV side** (show code + QR, poll until approved) | — | ➖ | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | **TV-only feature.** Needs backend endpoints to create code + poll status ❓ confirm they exist |
| F9 | TV code login — phone side (approve code) | `account_screen.dart` → `session.approveTvCode` (`/auth/tv/approve`) | 🟡 | ➖ | ➖ | ➖ | ➖ | ➖ | Add QR scan → deep link straight to approve |
| F10 | Who's watching (profiles) | `screens/profiles/whos_watching_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Horizontal focus row, big avatars |
| F11 | Edit profile | `screens/profiles/edit_profile_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Could be phone-only in v1 — ❓ decide |
| F12 | Profile PIN / parental PIN | `profiles/pin_sheet.dart`, `account/parental_pin_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Remote number keys + on-screen keypad |
| F13 | World switcher (TV world ↔ Bites) | `widgets/world_switcher.dart` | 🟡 | ❓ | ❓ | ❓ | ❓ | ❓ | Depends on Bites decision (F18) |
| F14 | TV world — Home (hero + rails) | `screens/tv/tv_home_screen.dart`, `widgets/rails.dart` | 🟡 mock data | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | Focusable rails, auto-scroll to focused card, hero updates on focus. Avoid heavy blur (`dart:ui`) on low-end TVs |
| F15 | Details page | `screens/details_screen.dart` | 🟡 mock data | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | Play / Resume / Trailer / My List as focusable buttons |
| F16 | Video / trailer player | `screens/trailer_player_screen.dart` (`video_player`) | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | Remote: OK = play/pause, ←/→ = seek, Back = exit. Needs HLS/DASH + DRM (§4) |
| F17 | Clips (vertical swipe videos) | `screens/clips/clips_screen.dart`, `widgets/clip_gestures.dart` | 🟡 mock data | ❓ | ❓ | ❓ | ❓ | ❓ | Swipe-based. Options: ➖ on TV in v1, or ↑/↓ remote navigation in a 9:16 frame |
| F18 | Bites world — home + player | `screens/bites/*` | 🟡 mock data | ❓ | ❓ | ❓ | ❓ | ❓ | Same question as Clips |
| F19 | Search | `screens/search_screen.dart` | 🟡 mock data | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | On-screen keyboard grid; voice search on ATV/FTV/TVOS later |
| F20 | My Space (my list, history) | `screens/my_space_screen.dart` | 🟡 mock data | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | "Continue watching" rail must sync across devices (backend) |
| F21 | Account | `screens/account/account_screen.dart` | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | TV v1: view plan, switch profile, sign out. Rest on phone |
| F22 | Sign out / session restore | `core/auth/session.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Secure storage differs per TV OS |

TV 🟡 above = v1 built on that platform with mock data (see §1 for how far each platform is verified).
TV v1 does **not** include yet: splash, profiles / PIN, Bites, Clips, world switcher, password/OTP sign-in.

TV code locations per feature: Flutter `lib/ui/tv/screens/` · web `tv/web/js/views.js` · Apple `tv/apple/ImaxxTV/Screens.swift` · Roku `tv/roku/components/MainScene.*`.

### Add new rows like this

```
| F23 | <feature> | <mobile file(s)> | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | <what the big-screen version needs, or why ➖> |
```

---

## 3. Shared foundations (do now — blocks every platform)

| # | Item | Why | Status |
|---|---|---|---|
| S1 | Split code into `lib/core/` (API, auth, models, repositories, player logic) + `lib/ui/mobile/` + `lib/ui/tv/` | TV UI reuses all logic; only the UI layer differs | 🟡 `lib/ui/tv/` exists; phone screens still in `lib/screens/` |
| S2 | Move screens off `data/mock_data.dart` onto repositories backed by the API | Every non-Flutter TV app (webOS, tvOS, Roku) can only use the API — mock data won't exist there | ⬜ |
| S3 | Create `ios/` platform | Not present yet | ⬜ |
| S4 | Keep actions separate from gestures (a tap, a swipe and a remote key call the same function) | So TV can trigger every action without gestures | ⬜ |
| S5 | Device-type detection (`isBigScreen`) + routing to `ui/tv` | One APK serves phone and Android TV/Fire TV | ✅ `lib/ui/tv/tv_platform.dart` + `MainActivity.kt` channel |
| S6 | Shared design tokens (colors, type, spacing) exported as JSON | So the web, tvOS and Roku apps match the Flutter app | ✅ `shared/design-tokens.json` |
| S7 | Backend: TV code login (create code, poll, approve) | F8/F9 | 🟡 approve endpoint exists |
| S8 | Backend: 16:9 hero art, title logos, TV banners per title | TV layouts need landscape artwork | ⬜ |
| S9 | Backend: continue-watching / watch-progress sync | Cross-device resume | ⬜ |
| S10 | Backend: device list + concurrent-stream limit | Many TVs per account | ⬜ |
| S11 | Analytics events identical across platforms (same event names) | Compare platforms fairly | ⬜ |
| S12 | Shared catalogue export for non-Flutter TV apps | Same content everywhere until the API serves it | ✅ `tool/export_shared_test.dart` → `shared/catalog.json` |
| S13 | Media hosting for Roku/VIDAA (they stream art + video from a URL) | Roku packages can't bundle media; VIDAA apps are hosted | ⬜ dev uses a local server |

---

## 4. Video pipeline (decide early)

| Item | Decision | Status |
|---|---|---|
| Streaming format | HLS (+ DASH if needed for some TVs) — adaptive bitrate | ❓ |
| DRM | Widevine (Android, ATV, FTV, Tizen, webOS) · FairPlay (iOS, tvOS) · PlayReady (Tizen, webOS, Roku) | ❓ |
| Encoding / packaging provider | ❓ choose one that does all three DRMs | ❓ |
| Max resolution per platform | 1080p everywhere at launch; 4K/HDR later | ❓ |
| Player per platform | Flutter: ❓ (`video_player` lacks full DRM — evaluate alternatives) · tvOS: AVPlayer · Roku: native Video node · Web TV: Shaka / platform AVPlay | ❓ |

---

## 5. Big-screen UI rules (every TV screen must pass)

- [ ] Fully usable with **↑ ↓ ← → OK Back** only — no touch, no swipes, no long-press
- [ ] Clear focus state on every focusable element (scale + outline/glow); focus never gets lost or invisible
- [ ] Back always works: closes overlay → goes up a level → exit confirm on Home
- [ ] Layout at 1920×1080, everything inside a 5% safe area (overscan)
- [ ] Body text ≥ 24px at 1080p; 5–7 posters per rail
- [ ] Landscape only
- [ ] Runs smoothly on a low-end TV (test on a cheap Android TV stick, not only the emulator)
- [ ] No text input needed except search and PIN

---

## 6. Store & account readiness

| Store | Account opened | Requirements checked | Assets (banner/icons/screens) | Submitted | Approved |
|---|---|---|---|---|---|
| Google Play (mobile + TV) | ❓ | ✅ Leanback intent, 320×180 banner, `touchscreen required=false` | 🟡 TV banner done | ⬜ | ⬜ |
| App Store (iOS + tvOS) | ❌ no account yet — nothing signed with any other account | ⬜ | ⬜ tvOS icon + Top Shelf needed | ⬜ | ⬜ |
| Amazon Appstore (Fire TV) | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| Samsung Seller Office | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| LG Seller Lounge | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| Roku Developer | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| VIDAA | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| JioTele OS | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |

---

## 7. Open decisions

| # | Question | Owner | Due | Answer |
|---|---|---|---|---|
| D1 | Samsung: `flutter-tizen` or web TV app? | | 2026-12-18 | Web TV app for now (one codebase with LG/VIDAA). Revisit only if it falls short on real Samsung TVs |
| D2 | LG/VIDAA: confirm web TV app; framework choice | | 2026-12-18 | Web TV app, plain HTML/JS (no framework) so old TV browsers run it |
| D3 | Do Clips / Bites ship on TV in v1? | | | |
| D4 | Streaming + DRM provider | | | |
| D5 | Who builds tvOS (Swift) and Roku (BrightScript)? In-house or contractor? | | | v1 written in this repo; someone must own testing on real Apple TV / Roku hardware |
| D6 | In-app purchase / sign-up rules on Apple TV and Roku stores | | | |
| D7 | Target markets (India only, or global?) — affects Roku/VIDAA/Jio priority | | | |

---

## 8. Change log

| Date | Change | Platforms affected | Parity rows updated |
|---|---|---|---|
| 2026-12-18 | Tracker created | all | F1–F22 |
| 2026-12-18 | TV v1 built: Home, Details, Player, Search, My Space, TV sign-in (placeholder code) for Android TV/Fire TV (Flutter), Samsung/LG/VIDAA (`tv/web`), Apple TV (`tv/apple`), Roku (`tv/roku`); shared catalogue + tokens export | ATV FTV TIZ WOS VDA TVOS ROKU | F8 F14–F16 F19–F21, S1 S5 S6 S12 S13 |
