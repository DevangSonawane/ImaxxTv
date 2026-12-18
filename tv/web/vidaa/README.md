# VIDAA (Hisense / Vu / Toshiba)

VIDAA runs HTML5 apps that are **hosted on our own server** and registered with
VIDAA through their partner programme (no installable package like Tizen/webOS).

1. `tool/sync_tv_assets.sh && tv/web/scripts/package.sh vidaa`
2. Host `dist/vidaa/` on HTTPS (e.g. `https://tv.imaxx.app/vidaa/`).
3. Submit the URL in the VIDAA partner portal. Back key = 8 and media keys are
   handled in `js/platform.js`.

Open item: confirm current VIDAA partner requirements (docs/platform-parity.md §6).
