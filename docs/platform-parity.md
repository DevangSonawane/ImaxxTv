# IMAXX — Platform Parity Tracker

> **Rule:** no feature is "done" until every platform column below is either ✅ or ➖ (with a reason).
> Every change to a screen, feature, API call or data model **must update this file in the same commit / PR**.
> Goal: phones and every TV platform launch together — TV never lags behind.

Last reviewed: 2026-12-22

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
| F6 | Google sign-in | `screens/auth/google_button.dart` → `core/auth/google_auth.dart` → `session.signInWithGoogle` | 🟡 built, hidden until `GOOGLE_SERVER_CLIENT_ID` is set | ➖ | ➖ | ➖ | ➖ | ➖ | Use code/QR login on TVs instead |
| F7 | Forgot password / recovery | `screens/auth/forgot_password_screen.dart` | 🟡 | ➖ | ➖ | ➖ | ➖ | ➖ | TV: "reset on your phone" message |
| F8 | **TV code login — TV side** (show code + QR, poll until approved) | — | ➖ | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | **TV-only.** `POST /auth/device/code` + poll `/auth/device/token`; an expired code is replaced by itself. Logic: `core/auth/device_sign_in.dart`, `tv/web/js/api.js`, `Session.swift`, `MainScene.brs`. QR code of `verificationUrlComplete` built on every TV; it stays hidden until the backend has a public activate URL (localhost today, S18) |
| F9 | TV code login — phone side (approve code) | My Space → "Sign in on TV" tile (also Account → Security): `account_screen.dart` `TvSignInScreen` → `session.approveTvCode` (`/auth/tv/approve`) | 🟡 | ➖ | ➖ | ➖ | ➖ | ➖ | Screen exists (code with or without the dash). The deep link `/activate?code=` is handled (F45); it works from a QR code once the website domain is set (S21) |
| F10 | Who's watching (profiles) | `screens/profiles/whos_watching_screen.dart` | 🟡 | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Big avatars in a focus row (`tv_profiles_page.dart`, `Account.swift`, web `views.js`); a plain list on Roku |
| F11 | Edit profile | `screens/profiles/edit_profile_screen.dart` | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | Could be phone-only in v1 — ❓ decide |
| F12 | Profile PIN / parental PIN | `profiles/pin_sheet.dart`, `account/parental_pin_screen.dart` | 🟡 | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | TV: PIN pad to open a locked profile (arrows + OK; number keys on ATV/FTV and web). Setting / changing the PIN stays on the phone |
| F13 | World switcher (TV world ↔ Bites) | `widgets/world_switcher.dart` | 🟡 | ❓ | ❓ | ❓ | ❓ | ❓ | Depends on Bites decision (F18) |
| F14 | TV world — Home (hero + rails) | `screens/tv/tv_home_screen.dart`, `widgets/rails.dart` → `core/catalogue/` (`GET /home?platform=`) | 🟡 API (bundled fallback) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | Rows drawn generically from `/home` (`hero_banner`, `continue_watching`, `top10`, poster / landscape). Phone sends `platform=mobile`, Flutter TV `tv`; every TV app sends `tv`; personal rows appear once a profile is picked. Shows/Movies/Kids chips → `page=series/movies/kids` (phone only). Row subtitles are shown on every platform. Avoid heavy blur (`dart:ui`) on low-end TVs |
| F15 | Details page | `screens/details_screen.dart` (`GET /titles/{slug}`, `…/seasons/{n}/episodes`, `…/similar`); coming-soon titles show "Coming soon" instead of Play; release date, audio/subtitle languages, writers/music, category chips (→ browse) | 🟡 API | 🟡 API | 🟡 API (seasons, episodes) | 🟡 same | 🟡 API (seasons, episodes), not run | 🟡 API (all episodes in one list), not run | Play / Resume / Trailer / My List as focusable buttons; seasons + episodes row; More like this. Age-limit 404 shows "not available". Rating line, Rate and Report buttons, cast and category buttons on every TV (Roku: behind one "Rate, report, cast & more" button, with More like this) |
| F16 | Video / trailer player | `screens/trailer_player_screen.dart`, `core/player/playback_controller.dart` | 🟡 main video + trailer | 🟡 main video + trailer | 🟡 main video + trailer | 🟡 main video + trailer | 🟡 main video + trailer, not run | 🟡 main video + trailer, not run | Play = `GET /titles/{id}/play` / `/episodes/{id}/play`: signed HLS, starts at the resume point; a series plays the episode to resume, else its first. Session heartbeat as often as `heartbeatIntervalSeconds` says; `410 SESSION_ENDED` plays again from the same second; `DELETE /playback/sessions/{id}` on close. Skip intro / next episode: F44, screen limit: F43. A failed stream gets one new link (max once a minute), as signed links expire. 402 → paywall (F29). Signed out → TV sign-in. Audio + subtitles: Flutter and web menus (web audio only where the TV exposes `audioTracks`), native menus on tvOS and Roku. Subtitles on Flutter / web use the `.vtt` file. No DRM at launch (§4) |
| F17 | Clips (vertical swipe videos) | `screens/clips/clips_screen.dart`, `widgets/clip_gestures.dart` | 🟡 mock data | ❓ | ❓ | ❓ | ❓ | ❓ | Swipe-based. Options: ➖ on TV in v1, or ↑/↓ remote navigation in a 9:16 frame |
| F18 | Bites world — home + player | `screens/bites/*` | 🟡 mock data | ❓ | ❓ | ❓ | ❓ | ❓ | Same question as Clips |
| F19 | Search | `screens/search_screen.dart` (`GET /search`, `/search/suggest`) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | Phone: type-ahead (250 ms) + submit, "Cast & crew" row, filter chips (type / genre / language / year) on results, paging, 429 message. TVs: on-screen keyboard → `/search` after a pause (no suggest/people row). Voice search on ATV/FTV/TVOS later |
| F20 | My Space (my list, continue watching, history) | `screens/my_space_screen.dart` (`/me/watchlist`, `/me/continue-watching`, `/me/history`, `/me/recommendations`), `screens/me_list_screen.dart` (paged "See all"; history shows "Watched"; long-press removes) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Continue watching, my list, history for the profile. Paged "See all", recommendations and remove from history are phone only. Cross-device resume works through F25 |
| F21 | Account | `screens/account/account_screen.dart` | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 | TV: plan (F30), notifications (F34), help (F36), playback settings, switch profile, sign out. An ended or blocked sign-in says why next to the new code. Rest on phone |
| F22 | Sign out / session restore | `core/auth/session.dart` | 🟡 | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Tokens: keystore (Flutter), localStorage (web), keychain (tvOS), registry (Roku). TV sign-ins last 365 days and renew on refresh |
| F23 | Browse grid ("See all", category / genre / language) | `screens/browse_screen.dart` (`GET /browse`, `/categories`, `/genres`, `/languages`), `widgets/filter_bar.dart` (type / genre / language / year + sort) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Phone: Categories chip → category grid, sort, paging. TV: "Browse" buttons (categories + genres) at the bottom of Home and category buttons on the title page → grid with movies / shows, sort and paging (`tv_browse_screen.dart`, web `sheets.js`, `More.swift`, Roku `Sheets.brs`; on Roku ✱ opens the menu and the filters). Language and year filters are phone only |
| F24 | Actor / crew page | `screens/person_screen.dart` (`GET /people/{id}`) | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Opened from cast names and search "Cast & crew" (search people: phone only). TV: cast buttons on the title page → photo, bio, titles (no photo on Roku) |
| F25 | Player progress heartbeat (`PUT /me/progress`) | `core/catalogue/catalogue_repository.dart` `ProgressReporter`, wired in both Flutter players | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Every 15 s + pause / exit (and seek on Flutter and web), main video only. Separate from the playback-session heartbeat (F16) |
| F26 | Age limit + kids home | API side (`X-Profile-Id`), `core/catalogue/catalogue_api.dart` | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 not run | 🟡 not run | Server filters by the profile; every TV app sends `X-Profile-Id` after "Who's watching" and reloads home |
| F27 | Locked profile mid-session (`403 PROFILE_LOCKED` → PIN → `verify-pin` → retry) | `core/catalogue/catalogue_api.dart` (`onProfileLocked`), `main.dart` | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 not run | 🟡 not run | ATV/FTV: PIN pad, then the call is retried. Web / Apple / Roku: back to "Who's watching", where the PIN pad is. Cancel → Who's watching |
| F28 | App Settings: audio language, Dolby audio, subtitles | `screens/settings/app_settings_screen.dart` (My Space → App Settings) → `core/settings/playback_settings.dart`, applied in `core/player/playback_controller.dart`; Dolby support from `MainActivity.kt` `audioCapabilities` | 🟡 | 🟡 (Account → Audio & subtitles, `tv_settings_page.dart`) | 🟡 (Account tab: audio language, subtitles) | 🟡 same | ➖ tvOS Settings → Video and Audio (Dolby Atmos, audio language, subtitles), which AVPlayer follows | ➖ Roku Settings → Audio and Accessibility → Captions, which the Video node follows | Stored per device, applied once when a video starts if the title has that language; the player menu still overrides. Dolby = prefer E-AC-3 / surround HLS renditions when the device can decode or pass them through; web TVs leave Dolby to the TV. **Staging streams are stereo AAC only (no Dolby, no separate audio languages), so only subtitles have a visible effect today** (S18). Dialogue boost / night mode not built: `video_player` gives no access to the audio output |
| F28 | Plans, checkout and plan change (`GET /plans`, `/coupons/validate`, `/checkout/*`, `/subscriptions/change`) | `core/payments/`, `screens/payments/plans_screen.dart`, `checkout_screen.dart`, `change_plan_screen.dart` | 🟡 API, real payment not tested | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | TV: Account → "Choose a plan" / "Change plan" lists the plans, and the phone pays by QR code (F46). Coupons, coins and comparing plans: on the phone ("Choose on my phone"). Cancelling: phone. Hidden for plans from support and while a change is waiting. Phone: Razorpay, auto-renewal choice, coupons and trials, upgrade / downgrade with the server's preview. `--dart-define=RAZORPAY=false` hides every buy button on the phone (§6) |
| F29 | Paywall (`402 PAYMENT_REQUIRED`, `details.options`) | `screens/payments/paywall_sheet.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Phone: plans / rent / buy buttons, then the title plays. TV: Subscribe / Rent / Buy buttons that open "Pay on your phone" (F46), then the title plays by itself. Also asks `GET /me/entitlements` every 10 s, for something bought elsewhere. `tv_paywall_screen.dart` + `core/payments/unlock_watcher.dart`, web `Views.paywall`, `Payments.swift`, `MainScene.brs` |
| F30 | My plan and my titles (`GET /me/entitlements`: plan, `upcoming`, rentals, purchases) | `screens/payments/subscription_screen.dart`, plan line in My Space | 🟡 API | 🟡 plan only | 🟡 plan only | 🟡 plan only | 🟡 plan only, not run | 🟡 plan only, not run | TV Account: plan, renewal or end date, "Basic starts on 20 Jan", and a button to choose or change it (F28). Plans from support (`admin`) say "Contact support". Rented / bought titles are listed on the phone only |
| F31 | Auto-renewal (view, cancel: `/me/autopay`, `/me/autopay/cancel`) | `screens/payments/subscription_screen.dart` | 🟡 API | ➖ | ➖ | ➖ | ➖ | ➖ | Managed on the phone or website; the TV points there |
| F32 | Payment history + GST invoices (`/me/billing`, `…/invoice` PDF) | `screens/payments/billing_screen.dart` | 🟡 API | ➖ | ➖ | ➖ | ➖ | ➖ | A PDF is no use on a TV; phone or website |
| F33 | App start: maintenance, forced / optional update (`GET /app/config`, `503 MAINTENANCE` from any call) | `core/app/app_status.dart`, `screens/startup/startup_gate.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Full-screen cover with "Try again" (`tv_status_gate.dart`, web `sheets.js`, `More.swift` `AppStatus`, Roku `Sheets.brs`). TVs say "update in the app store" as they can't open every store; an optional update is one line in Help |
| F34 | Notifications inbox (`GET /me/notifications`, `…/{id}/read`, `/read-all`) | `core/account/inbox.dart`, `screens/notifications_screen.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Account → Notifications (unread count). OK marks one read and opens its title; plans, payments and support links say "open on your phone" |
| F35 | Push notifications (`PUT` / `DELETE /me/push-token`) | `core/account/push.dart` | 🟡 built, off until the Firebase values are set | ➖ | ➖ | ➖ | ➖ | ➖ | TVs don't show push messages; the inbox (F34) has the same content |
| F36 | Help: FAQs, contact details, legal pages (`/faqs`, `/pages`, `/pages/{slug}`) | `core/account/support.dart`, `screens/help/help_screen.dart`, `page_screen.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Account → Help, also signed out (Roku: ✱). The remote scrolls the text of a legal page |
| F37 | Support requests (`/support/tickets…`) | `screens/help/tickets_screen.dart` | 🟡 API | ➖ | ➖ | ➖ | ➖ | ➖ | Writing with a remote is painful: Help on the TV points to the phone app |
| F38 | Report a problem (`POST /reports`) | `screens/help/report_sheet.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | Title page and player (↓; tvOS: transport bar). The TV sends the reason only, no message |
| F39 | Ratings and reviews (`/titles/{id}/review`, `/reviews`, `/reviews/{id}/report`) | `screens/reviews/reviews.dart` | 🟡 API | 🟡 stars only | 🟡 stars only | 🟡 stars only | 🟡 stars only, not run | 🟡 stars only, not run | TV: average + stars, change or remove (keeps the text written on the phone). Reading, writing and reporting reviews: phone |
| F40 | Downloads (`/me/downloads…`) | `core/downloads/downloads.dart`, `screens/downloads_screen.dart` | 🟡 API, not run on a device | ➖ | ➖ | ➖ | ➖ | ➖ | TVs are online and have little storage. The API gives phones an MP4 + licence; no DRM (§4) |
| F41 | IMAXX Coins and referral (`/me/coins`, `/me/referral`, `…/apply`), coins at checkout | `core/account/rewards.dart`, `screens/rewards_screen.dart`, `checkout_screen.dart` | 🟡 API | ➖ | ➖ | ➖ | ➖ | ➖ | Sharing and paying happen on the phone |
| F42 | Edit account (`PATCH /me`: name, language, notification choices) | `screens/account/edit_account_screen.dart` | 🟡 API | ➖ | ➖ | ➖ | ➖ | ➖ | Typing; done on the phone |
| F43 | Screen limit (`409 SCREEN_LIMIT_REACHED` → `DELETE /playback/devices/{id}`) | `screens/screen_limit_sheet.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | List of devices in use; OK stops one and the title plays |
| F44 | Skip intro, next episode, autoplay next (`markers`, `nextEpisode`) | `core/player/playback_controller.dart` | 🟡 API | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | OK takes the button on screen (Roku: ▲; tvOS: contextual action). Without a credits marker "Next" shows in the last 20 s. Autoplay can be turned off. Works from the player position, so HLS and a later DRM don't matter |
| F45 | Links that open the app (`https://<website>/…`, `imaxxtv://`), sharing a title | `core/links/`, `screens/links.dart` | 🟡 built, web links wait for the domain | ➖ | ➖ | ➖ | ➖ | ➖ | Nothing on a TV opens a web link. `/pay?code=…` opens "Pay for a TV" on the phone (F46), without a sign-in |
| F46 | Pay for a TV by QR code (`/checkout/qr…` on the TV, `/pay/{code}…` on the phone; TV_QR_PAYMENTS_API.md) | `core/payments/tv_payment.dart`, `screens/payments/tv_payment_screen.dart` (My Space → "Pay for a TV", or a `/pay` link) | 🟡 API, real payment not tested | 🟡 API | 🟡 API | 🟡 API | 🟡 API, not run | 🟡 API, not run | "Pay on your phone": item and price, QR code, big code, live status. An unscanned code is replaced before it runs out; Back cancels it. Then the title plays or the account shows the plan. While the pay URL is localhost the QR stays hidden and the page points to My Space → "Pay for a TV". TV: `core/payments/qr_checkout.dart` + `tv_pay_screen.dart`, web `Views.pay` + `app.js`, `Payments.swift` `PayView`, `MainScene.brs` `openPay`. QR encoders: `tv/web/js/qr.js`, `tv/roku/source/qr.brs`. **Website `/pay` page:** not in this repo; the website developer will send its URL (S26). No video, so HLS / DRM don't matter |

TV 🟡 above = v1 built on that platform (see §1 for how far each platform is verified). "API" = reads the Catalogue API
(CATALOGUE_API.md, `lib/core/catalogue/` · `tv/web/js/api.js` · `tv/apple/ImaxxTV/Catalog.swift` · `tv/roku/components/CatalogueTask.*`)
and falls back to the bundled catalogue while the API has no published titles (staging had none on 2026-12-18, so the API path is
only covered by tests: `test/catalogue_test.dart` for Flutter, a fake-XHR run for web; Apple builds; Roku not compiled).
TV v1 does **not** include yet: splash, profiles / PIN, Bites, Clips, world switcher, password/OTP sign-in.

TV code locations per feature: Flutter `lib/ui/tv/screens/` · web `tv/web/js/views.js` · Apple `tv/apple/ImaxxTV/Screens.swift` · Roku `tv/roku/components/MainScene.*`.

### Add new rows like this

```
| F47 | <feature> | <mobile file(s)> | 🟡 | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | <what the big-screen version needs, or why ➖> |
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
| S10 | Backend: device list + concurrent-stream limit | Many TVs per account | ✅ `409 SCREEN_LIMIT_REACHED` + `DELETE /playback/devices/{id}` (F43), `/me/devices` on the phone |
| S11 | Analytics events identical across platforms (same event names) | Compare platforms fairly | ⬜ |
| S12 | Shared catalogue export for non-Flutter TV apps | Same content everywhere until the API serves it | ✅ `tool/export_shared_test.dart` → `shared/catalog.json` |
| S13 | Media hosting for Roku/VIDAA (they stream art + video from a URL) | Roku packages can't bundle media; VIDAA apps are hosted | 🟡 API titles use CDN image + HLS URLs; bundled fallback still uses a local server |
| S14 | Backend: CORS for the web TV app | The API sends no `Access-Control-Allow-Origin`, so VIDAA (hosted) and browser testing can't read it; check Tizen/webOS packaged origins too | ✅ any origin, checked on staging. The API still sends `Cross-Origin-Resource-Policy: same-origin` on streams, so web players must load them in CORS mode (`crossorigin="anonymous"`) |
| S15 | Backend: the playback API (Part 8: `/titles/{id}/play`, episode playback) | Play currently opens the trailer everywhere; the heartbeat (F25) only runs for the main video | ✅ live and checked with a real account on 2026-12-21 (play, resume, heartbeat, close, 410 `SESSION_ENDED` after close, 402 paywall). The apps now follow `410` on the heartbeat |
| S16 | TV sign-in + profile pick on web / Apple / Roku | Without it those apps can only call the logged-out catalogue: no my list, continue watching, history, age limit, kids home | 🟡 built on all; Apple and Roku not run |
| S17 | Backend: catalogue content on staging | Staging returns no titles / home rows, so every app shows the bundled fallback | ✅ demo titles live; one test plan ("Basic (test)" ₹99 / month), *Steel City* to rent or buy |
| S18 | Backend: audio renditions — each audio language as its own HLS track, plus Dolby Digital Plus / Atmos (E-AC-3) next to stereo AAC | F28 audio language + Dolby settings, player audio menu. Staging masters only have `mp4a.40.2` muxed into the video, and `demo-multi-audio` returns `audioTracks: []` | ⬜ |
| S18 | Backend: public `verificationUrl` / `verificationUrlComplete`, and `payUrl` / `payUrlComplete` (`WEB_APP_URL`) | They point at `http://localhost:3000`, so no TV can show a QR code for sign-in or payment. The apps show it by themselves once the URL is public | ⬜ waiting for the website domain |
| S19 | Backend: document the answer of `POST /coupons/validate` | Not in PAYMENTS_API_v2; the phone app accepts several shapes and takes the real price from checkout | ✅ in APP_API.md |
| S20 | Payments: one signed-in test on staging | Entitlements, billing, autopay and checkout answers and the TV payment codes (F46) have only been tested with the documented JSON, never with a real account | ⬜ needs a staging login |
| S21 | Website domain, and its `/.well-known/assetlinks.json` (later `apple-app-site-association`) | Opens web links in the app (F45) and gives TVs a QR code (S18). Set `--dart-define=WEBSITE_HOST=…` | ⬜ waiting for the domain |
| S22 | Ads: which ad network, and the shape of `ads.config` | `GET /ads/config` and `ads` in the play answer are read, but staging returns `enabled: false, config: null` and no ad SDK is chosen, so no app can show an ad | ⬜ backend + business decision |
| S23 | Keys: Firebase (push, F35) and a Google OAuth client (F6) | Both are built and stay hidden or off without them: `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, `GOOGLE_SERVER_CLIENT_ID` | ⬜ |
| S24 | Admin content: support contacts, FAQs, legal pages, store links, minimum versions | Staging has none, so Help and legal pages are empty (F33, F36) | ⬜ |
| S25 | Backend: photo upload for the account | `PATCH /me` takes an `avatarUrl`, but no endpoint uploads a picture; the app doesn't offer it | ⬜ |
| S26 | Website: URL of the `/pay` page (TV_QR_PAYMENTS_API.md §5) | The QR code opens it on phones without the app, and in store builds without Razorpay. When it arrives: backend `WEB_APP_URL` (S18) and `--dart-define=WEBSITE_HOST=…` (S21) | ⬜ the website developer will send it; this repo only integrates the API |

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
`flutter build appbundle --dart-define=RAZORPAY=false`: it shows the plan, but no way to buy. That build also leaves `/pay` links to the website, so scanning a TV's code still works.

---

## 7. Open decisions

| # | Question | Owner | Due | Answer |
|---|---|---|---|---|
| D1 | Samsung: `flutter-tizen` or web TV app? | | 2026-12-18 | Web TV app for now (one codebase with LG/VIDAA). Revisit only if it falls short on real Samsung TVs |
| D2 | LG/VIDAA: confirm web TV app; framework choice | | 2026-12-18 | Web TV app, plain HTML/JS (no framework) so old TV browsers run it |
| D3 | Do Clips / Bites ship on TV in v1? | | | |
| D4 | Streaming + DRM provider | | | |
| D5 | Who builds tvOS (Swift) and Roku (BrightScript)? In-house or contractor? | | | v1 written in this repo; someone must own testing on real Apple TV / Roku hardware |
| D6 | In-app purchase / sign-up rules on Apple TV and Roku stores | | | No payment on the TV itself: it shows a code and the phone pays (F46). Still to check: whether Apple and Roku accept a paywall that sends people to pay on their phone |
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
| 2026-12-22 | APP_API.md completed. New everywhere: maintenance / update, notifications, help and legal pages, report a problem, star ratings, screen limit, skip intro / next episode / autoplay, server heartbeat interval and 410 recovery, row subtitles. New on TVs: browse grid and actor page. Phone only: downloads, support requests, written reviews, coins and referral, push, Google sign-in, edit account, links. New backend contract: `/app/config`, `/pages`, `/faqs`, `/support/tickets`, `/reports`, `/me/notifications`, `/me/push-token`, `/me/coins`, `/me/referral`, `/me/downloads`, `/titles/{id}/review(s)`, `/playback/devices/{id}` | AND IOS ATV FTV TIZ WOS VDA TVOS ROKU | F6 F9 F14–F16 F21 F23 F24 F33–F45, S10 S15 S19 S21–S25 |
| 2026-12-22 | Paying from a TV by QR code (TV_QR_PAYMENTS_API.md). TVs: "Pay on your phone" from the paywall, and choosing or changing a plan from Account. Phone: "Pay for a TV" in My Space and `/pay` links. New backend contract: `POST /checkout/qr`, `GET` / `DELETE /checkout/qr/{code}`, `GET /pay/{code}`, `POST /pay/{code}/checkout`, `/verify` | AND IOS ATV FTV TIZ WOS VDA TVOS ROKU | F28–F30 F45 F46, S18 S20 S26, D6 |
