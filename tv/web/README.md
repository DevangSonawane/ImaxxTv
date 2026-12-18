# IMAXX web TV app — Samsung Tizen · LG webOS · VIDAA

One plain HTML/CSS/JS app (no framework, no build step) so it runs on older TV
browsers (Tizen 3 / webOS 3, ≈ Chromium 47). Same screens as the Flutter TV app
(`lib/ui/tv/`): Home, Details, Player, Search, My Space, Account/TV sign-in.

| File | What |
|---|---|
| `js/api.js` | Catalogue API client (XHR): home, title page, episodes, similar, trailer, search |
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

## Not done yet
- Catalogue: `js/api.js` reads the Catalogue API and falls back to `media/catalog.js` while the API
  has no published titles. In a desktop browser the API is blocked by CORS (it sends no
  `Access-Control-Allow-Origin`), so you'll see the bundled catalogue there until the backend allows the TV origins.
- My Space / My List (`/me/…`) need the TV sign-in first.
- Player plays bundled MP4s and the API's HLS trailers; main video waits for the playback API (Part 8);
  DRM still needed (AVPlay on Tizen, Shaka elsewhere).
- TV sign-in shows a placeholder code until the backend has the TV code endpoints.
