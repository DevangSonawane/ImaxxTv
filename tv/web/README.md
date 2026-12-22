# IMAXX web TV app — Samsung Tizen · LG webOS · VIDAA

One plain HTML/CSS/JS app (no framework, no build step) so it runs on older TV
browsers (Tizen 3 / webOS 3, ≈ Chromium 47). Same screens as the Flutter TV app
(`lib/ui/tv/`): Home, Details, Player, Search, My Space, Account/TV sign-in.

| File | What |
|---|---|
| `js/api.js` | Catalogue API client (XHR): home, title page, episodes, similar, trailer, search |
| `js/qr.js` | QR encoder for the sign-in and payment pages |
| `js/platform.js` | Detects Tizen / webOS / VIDAA, maps remote key codes, exit behaviour |
| `js/focus.js` | Spatial navigation (arrow keys → nearest focusable), rail + page scrolling |
| `js/views.js` | HTML for each page from the shared catalogue |
| `js/player.js` | Full-screen remote-controlled player |
| `js/app.js` | Scaling to 1920×1080, tabs, back stack, key handling |
| `tizen/`, `webos/`, `vidaa/` | Store packaging per platform |

## Run

```bash
flutter test tool/export_shared_test.dart   # from the repo root: refresh shared/catalog.json
tool/sync_tv_assets.sh                      # copy catalogue + media into tv/web/media
cd tv/web && python3 -m http.server 8080    # open http://localhost:8080 — arrows, Enter, Esc
```

## Package

```bash
tv/web/scripts/package.sh tizen   # Samsung (.wgt) — needs Tizen Studio + Samsung certificate
tv/web/scripts/package.sh webos   # LG (.ipk)      — needs webOS CLI
tv/web/scripts/package.sh vidaa   # VIDAA (hosted)
```

## Sign-in and playback
Browsing works signed out. Play needs a sign-in: the Account tab shows a device code that the phone approves
(My Space → Sign in on TV), then "Who's watching" and, for locked profiles, a PIN pad. A desktop browser signs
in as `vidaa`, because the API only accepts TV platform names. The Account tab also has audio language and subtitle settings (`PlaySettings` in `js/player.js`, kept in localStorage), applied when a video starts. To use another API, set `window.IMAXX_API_BASE`
before `js/api.js` loads.

## Plans
The phone pays, never the TV. A `402` on Play offers Subscribe / Rent / Buy, and the Account tab "Choose a plan" /
"Change plan". Each opens "Pay on your phone": a code and QR code (`/checkout/qr`), polled until it is paid. Then the
title plays, or the account shows the new plan.

## Not done yet
- Run on real Samsung, LG and VIDAA TVs (tested in a desktop browser only).
- QR codes stay hidden until the backend has a public website URL (written steps show instead).
- Search filters. No DRM at launch.

## Test
`test/remote.js` walks through the app with a remote and a made-up API in a desktop browser; how to start it is at the top of the file.
