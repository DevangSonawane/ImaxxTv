# IMAXX — Platform Parity Tracker

> **Rule:** no feature is "done" until every platform column below is either ✅ or ➖ (with a reason).
> Every change to a screen, feature, API call or data model **must update this file in the same commit / PR**.
> Goal: phones and every TV platform launch together — TV never lags behind.

Last reviewed: 2026-12-20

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
| `ROKU` | Roku | Roku sticks / Roku TVs | BrightScript + SceneGraph | `tv/roku/` | Roku Channel Store | 🟡 v1 screens written, zip builds, passes the BrighterScript compiler check (2026-12-20); **not run on a Roku yet** |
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
| F8 | **TV code login — TV side** (show code + QR, poll until approved) | — | ➖ | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | **TV-only.** `POST /auth/device/code` + poll `/auth/device/token`; an expired code is replaced by itself. Logic: `core/auth/device_sign_in.dart`, `tv/web/js/api.js`, `Session.swift`, `MainScene.brs`. QR code of `verificationUrlComplete` built on every TV; it stays hidden until the backend has a public activate URL (localhost today, S18) |
| F9 | TV code login — phone side (approve code) | My Space → "Sign in on TV" tile (also Account → Security): `account_screen.dart` `TvSignInScreen` → `session.approveTvCode` (`/auth/tv/approve`) | 🟡 | ➖ | ➖ | ➖ | ➖ | ➖ | Screen exists (code with or without the dash). To do: deep link `/activate?code=` + QR scan, once the website domain is confirmed |
| F10 | Who's watching (profiles) | `screens/profiles/whos_watching_screen.dart` | 🟡 | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Big avatars in a focus row (`tv_profiles_page.dart`, `Account.swift`, web `views.js`); a plain list on Roku |
| F11 | Edit profile | `screens/profiles/edit_profile_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Could be phone-only in v1 — ❓ decide |
| F12 | Profile PIN / parental PIN | `profiles/pin_sheet.dart`, `account/parental_pin_screen.dart` | 🟡 | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | TV: PIN pad to open a locked profile (arrows + OK; number keys on ATV/FTV and web). Setting / changing the PIN stays on the phone |
| F13 | World switcher (TV world ↔ Bites) | `widgets/world_switcher.dart` | 🟡 | ❓ | ❓ | ❓ | ❓ | ❓ | Depends on Bites decision (F18) |
| F14 | TV world — Home (hero + rails) | `screens/tv/tv_home_screen.dart`, `widgets/rails.dart` → `core/catalogue/` (`GET /home?platform=`) | 🟡 API (bundled fallback) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | Rows drawn generically from `/home` (`hero_banner`, `continue_watching`, `top10`, poster / landscape). Phone sends `platform=mobile`, Flutter TV `tv`; every TV app sends `tv`; personal rows appear once a profile is picked. Shows/Movies/Kids chips → `page=series/movies/kids` (phone only). Avoid heavy blur (`dart:ui`) on low-end TVs |
| F15 | Details page | `screens/details_screen.dart` (`GET /titles/{slug}`, `…/seasons/{n}/episodes`, `…/similar`); coming-soon titles show "Coming soon" instead of Play; release date, audio/subtitle languages, writers/music, category chips (→ browse) | 🟡 API | 🟡 API | 🟡 API (seasons, episodes) | 🟡 same | 🟡 API (seasons, episodes), not run | 🟡 API (all episodes in one list), not run | Play / Resume / Trailer / My List as focusable buttons; seasons + episodes row; More like this. Age-limit 404 shows "not available". Cast → actor page only on phone (F24) |
| F16 | Video / trailer player | `screens/trailer_player_screen.dart`, `core/player/playback_controller.dart` | 🟡 main video + trailer | 🟡 main video + trailer | 🟡 main video + trailer | 🟡 main video + trailer | 🟡 main video + trailer, not run | 🟡 main video + trailer, not run | Play = `GET /titles/{id}/play` / `/episodes/{id}/play`: signed HLS, starts at the resume point; a series plays the episode to resume, else its first. Session heartbeat every 60 s, `DELETE /playback/sessions/{id}` on close. A failed stream gets one new link (max once a minute), as signed links expire. 402 → paywall (F29). Signed out → TV sign-in. Audio + subtitles: Flutter and web menus (web audio only where the TV exposes `audioTracks`), native menus on tvOS and Roku. Subtitles on Flutter / web use the `.vtt` file. No DRM at launch (§4) |
| F17 | Clips (vertical swipe videos) | `screens/clips/clips_screen.dart`, `widgets/clip_gestures.dart` | 🟡 mock data | ❓ | ❓ | ❓ | ❓ | ❓ | Swipe-based. Options: ➖ on TV in v1, or ↑/↓ remote navigation in a 9:16 frame |
| F18 | Bites world — home + player | `screens/bites/*` | 🟡 mock data | ❓ | ❓ | ❓ | ❓ | ❓ | Same question as Clips |
| F19 | Search | `screens/search_screen.dart` (`GET /search`, `/search/suggest`) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | Phone: type-ahead (250 ms) + submit, "Cast & crew" row, filter chips (type / genre / language / year) on results, paging, 429 message. TVs: on-screen keyboard → `/search` after a pause (no suggest/people row). Voice search on ATV/FTV/TVOS later |
| F20 | My Space (my list, continue watching, history) | `screens/my_space_screen.dart` (`/me/watchlist`, `/me/continue-watching`, `/me/history`, `/me/recommendations`), `screens/me_list_screen.dart` (paged "See all"; history shows "Watched"; long-press removes) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Continue watching, my list, history for the profile. Paged "See all", recommendations and remove from history are phone only. Cross-device resume works through F25 |
| F21 | Account | `screens/account/account_screen.dart` | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | TV v1: view plan (F30), switch profile, sign out. Rest on phone |
| F22 | Sign out / session restore | `core/auth/session.dart` | 🟡 | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Tokens: keystore (Flutter), localStorage (web), keychain (tvOS), registry (Roku). TV sign-ins last 365 days and renew on refresh |
| F23 | Browse grid ("See all", category / genre / language) | `screens/browse_screen.dart` (`GET /browse`, `/categories`, `/genres`, `/languages`), `widgets/filter_bar.dart` (type / genre / language / year + sort) | 🟡 API | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Phone: Categories chip → category grid, sort, paging. TV: needs a focusable grid page + category menu in the nav |
| F24 | Actor / crew page | `screens/person_screen.dart` (`GET /people/{id}`) | 🟡 API | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Opened from cast names and search "Cast & crew". TV: needs focusable cast row on details + person page |
| F25 | Player progress heartbeat (`PUT /me/progress`) | `core/catalogue/catalogue_repository.dart` `ProgressReporter`, wired in both Flutter players | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Every 15 s + pause / exit (and seek on Flutter and web), main video only. Separate from the 60 s playback-session heartbeat (F16) |
| F26 | Age limit + kids home | API side (`X-Profile-Id`), `core/catalogue/catalogue_api.dart` | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 not run | 🟡 not run | Server filters by the profile; every TV app sends `X-Profile-Id` after "Who's watching" and reloads home |
| F27 | Locked profile mid-session (`403 PROFILE_LOCKED` → PIN → `verify-pin` → retry) | `core/catalogue/catalogue_api.dart` (`onProfileLocked`), `main.dart` | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 not run | 🟡 not run | ATV/FTV: PIN pad, then the call is retried. Web / Apple / Roku: back to "Who's watching", where the PIN pad is. Cancel → Who's watching |
| F28 | App Settings: audio language, Dolby audio, subtitles | `screens/settings/app_settings_screen.dart` (My Space → App Settings) → `core/settings/playback_settings.dart`, applied in `core/player/playback_controller.dart`; Dolby support from `MainActivity.kt` `audioCapabilities` | 🟡 | 🟡 (Account → Audio & subtitles, `tv_settings_page.dart`) | 🟡 (Account tab: audio language, subtitles) | 🟡 same | ➖ tvOS Settings → Video and Audio (Dolby Atmos, audio language, subtitles), which AVPlayer follows | ➖ Roku Settings → Audio and Accessibility → Captions, which the Video node follows | Stored per device, applied once when a video starts if the title has that language; the player menu still overrides. Dolby = prefer E-AC-3 / surround HLS renditions when the device can decode or pass them through; web TVs leave Dolby to the TV. **Staging streams are stereo AAC only (no Dolby, no separate audio languages), so only subtitles have a visible effect today** (S18). Dialogue boost / night mode not built: `video_player` gives no access to the audio output |
| F28 | Plans, checkout and plan change (`GET /plans`, `/coupons/validate`, `/checkout/*`, `/subscriptions/change`) | `core/payments/`, `screens/payments/plans_screen.dart`, `checkout_screen.dart`, `change_plan_screen.dart` | 🟡 API, real payment not tested | ➖ | ➖ | ➖ | ➖ | ➖ | **No payment on a TV** (PAYMENTS_API_v2 §1): the phone or website buys and the TV unlocks. Phone: Razorpay, auto-renewal choice, coupons and trials, upgrade / downgrade with the server's preview. `--dart-define=RAZORPAY=false` hides every buy button (§6) |
| F29 | Paywall (`402 PAYMENT_REQUIRED`, `details.options`) | `screens/payments/paywall_sheet.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Phone: plans / rent / buy buttons, then the title plays. TV: "Scan to subscribe" with the sign-in QR (written steps until S18), prices as text, `GET /me/entitlements` every 10 s, then the title plays by itself. `tv_paywall_screen.dart` + `core/payments/unlock_watcher.dart`, web `Views.paywall`, `Payments.swift`, `MainScene.brs`. QR encoders: `tv/web/js/qr.js`, `tv/roku/source/qr.brs` |
| F30 | My plan and my titles (`GET /me/entitlements`: plan, `upcoming`, rentals, purchases) | `screens/payments/subscription_screen.dart`, plan line in My Space | 🟡 API | 🟡 plan only | 🟡 plan only | 🟡 plan only | 🟡 plan only, not run | 🟡 plan only, not run | TV Account: plan, renewal or end date, "Basic starts on 20 Jan", and where to change it. Plans from support (`admin`) say "Contact support". Rented / bought titles are listed on the phone only |
| F31 | Auto-renewal (view, cancel: `/me/autopay`, `/me/autopay/cancel`) | `screens/payments/subscription_screen.dart` | 🟡 API | ➖ | ➖ | ➖ | ➖ | ➖ | Managed on the phone or website; the TV points there |
| F32 | Payment history + GST invoices (`/me/billing`, `…/invoice` PDF) | `screens/payments/billing_screen.dart` | 🟡 API | ➖ | ➖ | ➖ | ➖ | ➖ | A PDF is no use on a TV; phone or website |

TV 🟡 above = v1 built on that platform (see §1 for how far each platform is verified). "API" = reads the Catalogue API
(CATALOGUE_API.md, `lib/core/catalogue/` · `tv/web/js/api.js` · `tv/apple/ImaxxTV/Catalog.swift` · `tv/roku/components/CatalogueTask.*`)
and falls back to the bundled catalogue while the API has no published titles (staging had none on 2026-12-18, so the API path is
only covered by tests: `test/catalogue_test.dart` for Flutter, a fake-XHR run for web; Apple builds; Roku not compiled).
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
| S2 | Move screens off `data/mock_data.dart` onto repositories backed by the API | Every non-Flutter TV app (webOS, tvOS, Roku) can only use the API — mock data won't exist there | 🟡 TV world catalogue on `core/catalogue/CatalogueRepository` (bundled data only as fallback); Bites / Clips still mock (no API yet) |
| S3 | Create `ios/` platform | Not present yet | ⬜ |
| S4 | Keep actions separate from gestures (a tap, a swipe and a remote key call the same function) | So TV can trigger every action without gestures | ⬜ |
| S5 | Device-type detection (`isBigScreen`) + routing to `ui/tv` | One APK serves phone and Android TV/Fire TV | ✅ `lib/ui/tv/tv_platform.dart` + `MainActivity.kt` channel |
| S6 | Shared design tokens (colors, type, spacing) exported as JSON | So the web, tvOS and Roku apps match the Flutter app | ✅ `shared/design-tokens.json` |
| S7 | Backend: TV code login (create code, poll, approve) | F8/F9 | ✅ device-code endpoints live; website domain for `verificationUrl` pending |
| S8 | Backend: 16:9 hero art, title logos, TV banners per title | TV layouts need landscape artwork | ⬜ |
| S9 | Backend: continue-watching / watch-progress sync | Cross-device resume | ✅ API has `PUT /me/progress`, `/me/continue-watching`; app side F25 |
| S10 | Backend: device list + concurrent-stream limit | Many TVs per account | ⬜ |
| S11 | Analytics events identical across platforms (same event names) | Compare platforms fairly | ⬜ |
| S12 | Shared catalogue export for non-Flutter TV apps | Same content everywhere until the API serves it | ✅ `tool/export_shared_test.dart` → `shared/catalog.json` |
| S13 | Media hosting for Roku/VIDAA (they stream art + video from a URL) | Roku packages can't bundle media; VIDAA apps are hosted | 🟡 API titles use CDN image + HLS URLs; bundled fallback still uses a local server |
| S14 | Backend: CORS for the web TV app | The API sends no `Access-Control-Allow-Origin`, so VIDAA (hosted) and browser testing can't read it; check Tizen/webOS packaged origins too | ✅ any origin, checked on staging. The API still sends `Cross-Origin-Resource-Policy: same-origin` on streams, so web players must load them in CORS mode (`crossorigin="anonymous"`) |
| S15 | Backend: the playback API (Part 8: `/titles/{id}/play`, episode playback) | Play currently opens the trailer everywhere; the heartbeat (F25) only runs for the main video | ✅ live and checked with a real account on 2026-12-21 (play, resume, heartbeat, close, 410 `SESSION_ENDED` after close, 402 paywall). Apps ignore heartbeat errors for now |
| S16 | TV sign-in + profile pick on web / Apple / Roku | Without it those apps can only call the logged-out catalogue: no my list, continue watching, history, age limit, kids home | 🟡 built on all; Apple and Roku not run |
| S17 | Backend: catalogue content on staging | Staging returns no titles / home rows, so every app shows the bundled fallback | ✅ demo titles live; one test plan ("Basic (test)" ₹99 / month), *Steel City* to rent or buy |
| S18 | Backend: audio renditions — each audio language as its own HLS track, plus Dolby Digital Plus / Atmos (E-AC-3) next to stereo AAC | F28 audio language + Dolby settings, player audio menu. Staging masters only have `mp4a.40.2` muxed into the video, and `demo-multi-audio` returns `audioTracks: []` | ⬜ |
| S18 | Backend: public `verificationUrl` / `verificationUrlComplete` | They point at `http://localhost:3000/activate`, so no TV can show a QR code. The apps show it by themselves once the URL is public | ⬜ waiting for the website domain |
| S19 | Backend: document the answer of `POST /coupons/validate` | Not in PAYMENTS_API_v2; the phone app accepts several shapes and takes the real price from checkout | ⬜ |
| S20 | Payments: one signed-in test on staging | Entitlements, billing, autopay and checkout answers have only been tested with the documented JSON, never with a real account | ⬜ needs a staging login |

---

## 4. Video pipeline (decide early)

| Item | Decision | Status |
|---|---|---|
| Streaming format | HLS on every platform; audio renditions + WebVTT subtitles inside the manifest | ✅ |
| DRM | None at launch: signed, expiring URLs (play 6 h, trailer 4 h). If IMAXX turns DRM on: Widevine (Android, ATV, FTV, Tizen, webOS) · FairPlay (iOS, tvOS) · PlayReady (Tizen, webOS, Roku) | ✅ launch / ❓ later |
| Encoding / packaging provider | ❓ choose one that does all three DRMs | ❓ |
| Max resolution per platform | Set by the plan: the manifest only has allowed qualities (free = 480p) | ✅ |
| Audio | Stereo AAC everywhere; Dolby Digital Plus / Atmos as extra HLS renditions when the backend adds them (S18). Players pick by language + device support (F28) | 🟡 |
| Player per platform | Flutter: `video_player` (would need replacing for DRM) · tvOS: AVPlayer · Roku: native Video node · Web TV: native `<video>` HLS | 🟡 |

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

**Payments in store builds:** Google Play and the App Store reject apps that sell digital subscriptions through an outside
payment method such as Razorpay. The phone app has Razorpay **on** by default. Build the store version with
`flutter build appbundle --dart-define=RAZORPAY=false`: it shows the plan, but no way to buy.

---

## 7. Open decisions

| # | Question | Owner | Due | Answer |
|---|---|---|---|---|
| D1 | Samsung: `flutter-tizen` or web TV app? | | 2026-12-18 | Web TV app for now (one codebase with LG/VIDAA). Revisit only if it falls short on real Samsung TVs |
| D2 | LG/VIDAA: confirm web TV app; framework choice | | 2026-12-18 | Web TV app, plain HTML/JS (no framework) so old TV browsers run it |
| D3 | Do Clips / Bites ship on TV in v1? | | | |
| D4 | Streaming + DRM provider | | | |
| D5 | Who builds tvOS (Swift) and Roku (BrightScript)? In-house or contractor? | | | v1 written in this repo; someone must own testing on real Apple TV / Roku hardware |
| D6 | In-app purchase / sign-up rules on Apple TV and Roku stores | | | No payment on TVs (PAYMENTS_API_v2 §1). Still to check: whether Apple and Roku accept the "Scan to subscribe" text |
| D8 | Phone store builds: ship without buying (`RAZORPAY=false`), or add Google Play Billing / Apple In-App Purchase? | | before the first store submission | |
| D7 | Target markets (India only, or global?) — affects Roku/VIDAA/Jio priority | | | |

---

## 8. Change log

| Date | Change | Platforms affected | Parity rows updated |
|---|---|---|---|
| 2026-12-18 | Tracker created | all | F1–F22 |
| 2026-12-18 | TV v1 built: Home, Details, Player, Search, My Space, TV sign-in (placeholder code) for Android TV/Fire TV (Flutter), Samsung/LG/VIDAA (`tv/web`), Apple TV (`tv/apple`), Roku (`tv/roku`); shared catalogue + tokens export | ATV FTV TIZ WOS VDA TVOS ROKU | F8 F14–F16 F19–F21, S1 S5 S6 S12 S13 |
| 2026-12-18 | Catalogue API (CATALOGUE_API.md) wired end to end: home rows, title page + seasons/episodes, similar, HLS trailers, search + suggest, browse grid, actor page, my list, continue watching, history, recommendations, progress heartbeat (ready for Part 8). Bundled catalogue kept as fallback | AND IOS ATV FTV TIZ WOS VDA TVOS ROKU | F14–F16 F19 F20 F23–F26, S2 S9 S13–S17 |
| 2026-12-18 | Catalogue API gaps closed (phone): PROFILE_LOCKED PIN + retry, browse/search filters from `/genres` + `/languages`, paged My List / History with "Watched", recommendations row (`basedOn`), coming-soon titles, extra title-page info. Backend request for TV drafted | ATV FTV TIZ WOS VDA TVOS ROKU | F15 F19 F20 F23 F27 |
| 2026-12-18 | Backend TV work wired in: main-video playback with resume, session heartbeat, expired-link recovery, audio/subtitles; TV device-code sign-in, profiles, PIN pad, sign out; my list / continue watching / history / progress on web, Apple and Roku; season picker on web + Apple, episodes list on Roku | AND IOS ATV FTV TIZ WOS VDA TVOS ROKU | F8 F10 F12 F15 F16 F20 F22 F25–F27, S7 S14–S17 |
| 2026-12-20 | Payments API v2 (PAYMENTS_API_v2.md). Phone: plans, Razorpay checkout, coupons and trials, rent / buy, plan change, auto-renewal, payment history, invoices. TVs: paywall with QR and automatic unlock, plan on Account, QR on sign-in. Website and admin panel are not in this repo. New backend contract: `/plans`, `/me/entitlements`, `/me/autopay`, `/me/billing`, `/checkout/*`, `/subscriptions/change`, `/coupons/validate` | AND IOS ATV FTV TIZ WOS VDA TVOS ROKU | F8 F16 F21 F28–F32, S17–S20, D6 D8 |
| 2026-12-21 | Phone: "Sign in on TV" moved up to a My Space tile (was only under Account → Security); every TV sign-in page now says "My Space → Sign in on TV" | AND IOS ATV FTV TIZ WOS VDA TVOS ROKU | F8 F9 |
| 2026-12-21 | Real signed-in playback checked on staging. App Settings: audio language, Dolby audio (Android detects decode / HDMI passthrough), subtitles; on phone, Android TV / Fire TV and web TVs; tvOS and Roku use their system settings | AND IOS ATV FTV TIZ WOS VDA (TVOS ROKU ➖) | F28, S15, S18, §4 |
