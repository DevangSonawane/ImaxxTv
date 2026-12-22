# IMAXX for Apple TV (tvOS 17+, SwiftUI)

Native app — Flutter has no official tvOS support. Same screens as the other
TV apps: Home (backdrop follows focus), Details, Player, Search, My Space,
Account / TV sign-in. Uses native tvOS pieces: card focus effect, top tab bar,
`AVPlayerViewController` (Siri Remote scrubbing), `.searchable` keyboard.

| File | What |
|---|---|
| `ImaxxTV/ImaxxTVApp.swift` | Entry + tab bar |
| `ImaxxTV/Catalog.swift` | Catalogue API client + `CatalogStore` (falls back to `Media/catalog.json` while the API has no titles) |
| `ImaxxTV/Session.swift` | Device-code sign-in, profiles, token refresh, keychain |
| `ImaxxTV/Payments.swift` | Plan card, plans, paywall and "Pay on your phone" (a code from `/checkout/qr`; plays once the phone has paid), QR codes |
| `ImaxxTV/Account.swift` | Account tab, sign-in code, Who's watching, PIN pad |
| `ImaxxTV/More.swift` | Maintenance / update, screen limit, ratings, reports, browse, people, notifications, help |
| `ImaxxTV/Screens.swift` | Home, Details, Player, Search, My Space |
| `ImaxxTV/Components.swift` | Art, rails, buttons |
| `ImaxxTV/Theme.swift` | Design tokens |
| `ImaxxTV/Media/` | Copied in by `tool/sync_tv_assets.sh` (git-ignored) |

## Build (simulator, no Apple account needed)

```bash
tool/sync_tv_assets.sh   # from the repo root
cd tv/apple
xcodebuild -project ImaxxTV.xcodeproj -scheme ImaxxTV -sdk appletvsimulator \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

To run it you need a tvOS simulator runtime (Xcode → Settings → Components → tvOS).

## Signing / App Store
**No development team is set on purpose** — there is no IMAXX Apple Developer
account yet. When the company account exists, set `DEVELOPMENT_TEAM` (target
ImaxxTV → Signing & Capabilities) and change the bundle ID `tv.imaxx.appletv`
if needed. Also still needed: tvOS app icon + Top Shelf image (layered brand
assets), QR codes on the sign-in and payment pages (built, hidden until the website URL is public). No DRM at launch.

Sign-in, profiles and main-video playback compile but have not been run.
