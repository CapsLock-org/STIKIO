# WhatsApp third-party sticker pack integration (Android + iOS)

Dense technical notes from the official WhatsApp/stickers sample apps and READMEs (main branch as of research date Dec 2025 / early 2026 context). Secondary sources used only where official docs are silent (package visibility `<queries>`, consumer in-app sticker creation).

## How does Android add a sticker pack to WhatsApp (Intent action, package name, extras)?

### Takeaway
Android sticker apps do **not** push binary sticker bytes through the Intent. They expose packs via an exported `ContentProvider`, then launch WhatsApp with action `com.whatsapp.intent.action.ENABLE_STICKER_PACK` and three string extras; WhatsApp then reads the pack from the provider and prompts the user to confirm.

### Cited Findings
- Flow: (1) app exposes sticker metadata + files via `ContentProvider`; (2) app sends Intent with authority, pack identifier, and pack name; (3) after user confirms, WhatsApp remembers the **authority + identifier** pair and loads stickers into the sticker tray — [Android README – Advanced development](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Intent action (must not change): `com.whatsapp.intent.action.ENABLE_STICKER_PACK` — [Android README – Intent](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [AddStickerPackActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/AddStickerPackActivity.java)
- Intent extras (string keys WhatsApp expects; sample constants must not change):
  - `sticker_pack_id` → pack `identifier` from `contents.json`
  - `sticker_pack_authority` → ContentProvider authority (`BuildConfig.CONTENT_PROVIDER_AUTHORITY` in sample)
  - `sticker_pack_name` → pack display name
  — [Android README – Intent](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [StickerPackDetailsActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerPackDetailsActivity.java) (`EXTRA_STICKER_PACK_ID`, `EXTRA_STICKER_PACK_AUTHORITY`, `EXTRA_STICKER_PACK_NAME`)
- Sample launches with `startActivityForResult(intent, 200)` (`ADD_PACK = 200`) — [AddStickerPackActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/AddStickerPackActivity.java)
- Target packages when directing to a specific WhatsApp app:
  - Consumer: `com.whatsapp`
  - Business: `com.whatsapp.w4b`
  Sample uses `intent.setPackage(whatsappPackageName)` when only one of the two still needs the pack; otherwise `Intent.createChooser(...)` — [AddStickerPackActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/AddStickerPackActivity.java); [WhitelistCheck.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/WhitelistCheck.java)
- Users must explicitly add each pack one-by-one; do not implement “add all packs” — [Android README – Sticker art and app requirements](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- On `RESULT_CANCELED`, WhatsApp may return extra `validation_error` (string) for developers; sample shows it only in `DEBUG` builds — [AddStickerPackActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/AddStickerPackActivity.java)
- Unofficial reverse-engineering notes (not from WhatsApp) also list result extras such as `add_successful`, `already_added`, and user-cancel flags; treat as secondary — [baron0 WA_STICKERS docs](https://docs.baron0.com/WA_STICKERS/)

### Inferences
- The Intent is a handshake (“add this pack identity”), not a file transfer. File bytes travel only through ContentProvider `openAssetFile`.
- For API 30+ package visibility, apps typically need `<queries>` for `com.whatsapp` / `com.whatsapp.w4b` so `setPackage`, package checks, and whitelist ContentProvider resolve work (widely reported in WhatsApp/stickers issues; not spelled out in the Android README).

### Gaps
- Official README does not document the full set of Activity result extras beyond `validation_error`.
- Official README does not show a `<queries>` manifest snippet; need community issues / Android package-visibility docs for that requirement.

## What ContentProvider contract does WhatsApp expect (authority, paths, columns)?

### Takeaway
WhatsApp queries four URI patterns under your app’s authority (which **must start with your package name**), with fixed path segments and column names. Metadata comes from cursor rows; sticker/tray binaries come from `openAssetFile` as WebP (stickers) or PNG (tray).

### Cited Findings
- Authority rule: `BuildConfig.CONTENT_PROVIDER_AUTHORITY` must start with the app package name or `onCreate` throws `IllegalStateException` — [StickerContentProvider.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerContentProvider.java)
- Sample authority: `com.example.samplestickerapp.stickercontentprovider` — [Android README – ContentProvider](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Manifest requirements for the provider: `android:exported="true"`, `android:enabled="true"`, `android:readPermission="com.whatsapp.sticker.READ"` — [Android README – ContentProvider](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- URI paths (do not change UriMatcher values):
  1. `content://<authority>/metadata` — all packs
  2. `content://<authority>/metadata/<pack_identifier>` — one pack
  3. `content://<authority>/stickers/<pack_identifier>` — sticker list for a pack
  4. `content://<authority>/stickers_asset/<pack_identifier>/<sticker_file_name>` — binary via `AssetFileDescriptor`
  — [Android README – ContentProvider](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [StickerContentProvider.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerContentProvider.java)
- Metadata cursor columns (comment: “Do not change… used by WhatsApp”):
  - `sticker_pack_identifier`
  - `sticker_pack_name`
  - `sticker_pack_publisher`
  - `sticker_pack_icon` (tray file name)
  - `android_play_store_link`
  - `ios_app_download_link`
  - `sticker_pack_publisher_email`
  - `sticker_pack_publisher_website`
  - `sticker_pack_privacy_policy_website`
  - `sticker_pack_license_agreement_website`
  - `image_data_version`
  - `whatsapp_will_not_cache_stickers` (boolean as 0/1; **deprecated** — see updates)
  - `animated_sticker_pack` (boolean as 0/1)
  — [StickerContentProvider.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerContentProvider.java)
- Stickers cursor columns: `sticker_file_name`, `sticker_emoji` (comma-joined), `sticker_accessibility_text` — [StickerContentProvider.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerContentProvider.java)
- MIME types from `getType`: metadata dir/item, stickers dir, `image/webp` for sticker assets, `image/png` for tray icon — [StickerContentProvider.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerContentProvider.java)
- Pack identity for WhatsApp = **authority + identifier**, not name alone — [Android README – Overview](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); wrong id in Intent is a common bug — [Issue #291](https://github.com/WhatsApp/stickers/issues/291)

### Inferences
- No Android `FileProvider` is part of the official sticker contract; WhatsApp’s access is gated by `com.whatsapp.sticker.READ` on your ContentProvider.
- Serving files from internal/external storage is supported by returning `AssetFileDescriptor` from a `ParcelFileDescriptor` (sample snippet in README).

### Gaps
- Exact WhatsApp-side validation order / which queries are mandatory vs optional is not fully specified beyond the sample and README.
- Official raw `AndroidManifest.xml` fetch returned empty XML in this research pass; provider attributes are documented in README prose rather than a reliably fetched manifest snippet.

## How does iOS integrate sticker packs with WhatsApp?

### Takeaway
iOS has **no ContentProvider equivalent**. The third-party app serializes one pack as JSON → `Data`, puts it on `UIPasteboard` under UTI `net.whatsapp.third-party.sticker-pack` (local-only, ~60s expiry), then opens URL scheme `whatsapp://stickerPack`. WhatsApp reads the pasteboard and shows an add preview. After import, stickers live inside WhatsApp; the third-party app can be deleted.

### Cited Findings
- High-level API: build `StickerPack`, `addSticker(...)`, then `stickerPack.sendToWhatsApp { completed in ... }` — [iOS README – API documentation](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Pasteboard + URL scheme contract:
  - UTI / pasteboard type: `net.whatsapp.third-party.sticker-pack`
  - Expiration: 60 seconds; `localOnly: true` on iOS 10+
  - URL: `whatsapp://stickerPack`
  — [Interoperability.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/Interoperability.swift); [iOS README – Structure of the JSON](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Detection helper: `UIApplication.shared.canOpenURL(URL(string: "whatsapp://")!)` — [Interoperability.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/Interoperability.swift)
- `Info.plist` must declare:
  ```xml
  <key>LSApplicationQueriesSchemes</key>
  <array>
    <string>whatsapp</string>
  </array>
  ```
  — [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Pasteboard JSON structure (one pack per send):
  - Top-level: `ios_app_store_link`, `android_play_store_link`, `identifier`, `name`, `publisher`, `tray_image` (**Base64 PNG** of tray), `stickers[]`
  - Each sticker: `image_data` (**Base64 WebP**), optional `emojis` (max 3), optional `accessibility_text`
  — [iOS README – Structure of the JSON](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Bundle ID must **not** contain default sample id `WA.WAStickersThirdParty` (`Interoperability` fatals if it does) — [Interoperability.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/Interoperability.swift); [iOS README – Required before you publish](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- After adding stickers to WhatsApp, user may uninstall the sticker app and keep sending those stickers — [iOS README – Overview](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Apple App Store: sample app UI must not be submitted as-is; WhatsApp recommends apps with **more functionality than simply exporting stickers** — [root README – IMPORTANT NOTICE ABOUT iOS APPS](https://github.com/WhatsApp/stickers/blob/main/README.md); [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)

### Inferences
- iOS integration is a one-shot copy into WhatsApp; Android’s ContentProvider model can keep serving updates (with `image_data_version`) while the app remains installed.
- iOS tray must be PNG-in-Base64 while sticker images must be WebP-in-Base64 — easy to get wrong.

### Gaps
- No official iOS equivalent of Android’s whitelist ContentProvider for “is this pack already added?”
- No official documentation of WhatsApp Business iOS package/URL differences for sticker import.

## Pack metadata schema (`contents.json` / iOS `sticker_packs.wasticker`) and publisher / store links

### Takeaway
Android ships pack metadata primarily in `assets/contents.json`; iOS sample uses `sticker_packs.wasticker` (same conceptual fields). Shared art limits apply on both platforms. Optional publisher/privacy/license websites and store links surface in WhatsApp when users inspect stickers.

### Cited Findings
- App may contain **1–10 packs** (Android README); each pack 3–30 stickers; static **or** animated, never mixed — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md); [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift)
- Image constraints:
  - Stickers: exactly **512×512**, WebP
  - Static ≤ **100 KB**; animated ≤ **500 KB**
  - Animated: frame duration ≥ **8 ms**; total duration ≤ **10 s**
  - Tray: static; README says **96×96**, ≤ **50 KB** (Android sample validator allows tray height/width between 24–512 while still enforcing ≤50 KB) — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [StickerPackValidator.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerPackValidator.java); [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift)
- `contents.json` pack fields (sample): `identifier`, `name`, `publisher`, `tray_image_file`, `image_data_version`, `avoid_cache` (deprecated), `publisher_email`, `publisher_website`, `privacy_policy_website`, `license_agreement_website`, optional `animated_sticker_pack`, `stickers[]` with `image_file`, `emojis`, `accessibility_text` — [contents.json](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/assets/contents.json); [Android README – Modifying contents.json](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Identifier/name/publisher: ≤128 chars; identifier charset `a-z A-Z 0-9 _ - .` and space — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); validator also allows `'` and rejects `..` — [StickerPackValidator.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerPackValidator.java)
- Emojis: Android README says **required**, up to 3; sample validator requires **at least 1** and max 3 — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [StickerPackValidator.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerPackValidator.java). iOS README marks `emojis` as optional — [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Accessibility text optional: static ≤125 chars, animated ≤255 — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift)
- Optional top-level / pack store links:
  - Android Play: `https://play.google.com/store/apps/details?id=<package>`
  - iOS App Store link field present on both platforms
  - Validator requires Play host `play.google.com` and Apple host `itunes.apple.com` when set — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [StickerPackValidator.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerPackValidator.java)
- Optional websites: `publisher_website`, `privacy_policy_website`, `license_agreement_website` — must start with `http`/`https` — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- **`avoid_cache` deprecated**: “As of version **2.25.9.78** WhatsApp will ignore this flag and always cache stickers.” — [Android README – Modifying contents.json](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Caching history: Sept 2019 announcement introduced `image_data_version` because WhatsApp began caching stickers at add-time instead of always reading the provider live — [Wiki: Sticker Updates Sept 30, 2019](https://github.com/WhatsApp/stickers/wiki/Sticker-Updates:-September-30,-2019)

### Inferences
- Publisher website fields are optional metadata for users/compliance UX inside WhatsApp, not required for the Intent handshake.
- Treat Android emoji tagging as effectively required for production packs even if iOS docs say optional.

### Gaps
- Mapping of every `contents.json` key → ContentProvider column is clear for main fields; less official prose for `publisher_email` beyond sample code.
- Whether App Store links must still use `itunes.apple.com` vs newer `apps.apple.com` hosts is only constrained by the sample validator’s domain check (`itunes.apple.com`).

## How to detect if WhatsApp is installed and if a pack is already present?

### Takeaway
**Android:** detect consumer/Business packages; query WhatsApp’s whitelist ContentProviders. **iOS:** only reliably detect install via `canOpenURL("whatsapp://")` after declaring `LSApplicationQueriesSchemes`; no official “already added” API.

### Cited Findings
- Android install check: `PackageManager.getApplicationInfo("com.whatsapp"|"com.whatsapp.w4b")` and `enabled` — [WhitelistCheck.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/WhitelistCheck.java)
- Android already-added query:
  - Consumer authority: `com.whatsapp.provider.sticker_whitelist_check`
  - Business authority: `com.whatsapp.w4b.provider.sticker_whitelist_check`
  - Path: `is_whitelisted`
  - Query params: `authority` = your sticker ContentProvider authority; `identifier` = pack id
  - Result column: `result` → `1` added, `0` not added; null ⇒ invalid query or old WhatsApp
  - Example URI: `content://com.whatsapp.provider.sticker_whitelist_check/is_whitelisted?authority=...&identifier=...`
  — [Android README – Check if pack is added](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [WhitelistCheck.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/WhitelistCheck.java)
- Sample UI: if whitelisted in both installed apps, hide Add button / show “already added”; if only one of consumer/Business has it, still offer Add for the other — [StickerPackDetailsActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerPackDetailsActivity.java); [AddStickerPackActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/AddStickerPackActivity.java)
- Apps can only query **their own** packs’ whitelist status — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- iOS install: `canOpenURL` + `LSApplicationQueriesSchemes` containing `whatsapp` — [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md); [Interoperability.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/Interoperability.swift)
- Android 11+ package visibility: developers report needing `<queries><package android:name="com.whatsapp"/><package android:name="com.whatsapp.w4b"/></queries>` or whitelist checks / add flow break with “update WhatsApp” style failures — [Issue #841](https://github.com/WhatsApp/stickers/issues/841); [Issue #833](https://github.com/WhatsApp/stickers/issues/833); [Android `<queries>` docs](https://developer.android.com/guide/topics/manifest/queries-element)

### Inferences
- `WhitelistCheck.isWhitelisted` returns true only if the pack is whitelisted in **every WhatsApp variant that is installed** (missing variant is treated as “ok”/true for that branch).
- On iOS, “already added” UX must be approximate (local prefs) unless undocumented APIs exist.

### Gaps
- Official Android README does not document `<queries>` despite it being required for targetSdk 30+ in practice.
- No official iOS pack-presence API found in WhatsApp/stickers.

## Updating packs (`image_data_version`)

### Takeaway
Keep the same authority + identifier. Bump `image_data_version` whenever sticker files or tray change so WhatsApp refreshes its cache. Re-sending the enable Intent for an already-whitelisted pack typically shows “already added”; content refresh is driven by version + WhatsApp’s cache logic, not by a separate “update pack” Intent.

### Cited Findings
- `image_data_version`: string representing overall sticker/tray version; update when stickers or tray change so WhatsApp updates cached content — [Android README – Modifying contents.json / Update image data version](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Also bump after user-driven add/update/delete inside dynamic sticker maker apps — [Android README – Update image data version](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Introduced because WhatsApp caches stickers at add time (battery-saving / slow ContentProvider issues) — [Wiki Sept 30, 2019](https://github.com/WhatsApp/stickers/wiki/Sticker-Updates:-September-30,-2019)
- Developer reports: after bumping version, WhatsApp may still show “pack already added” while still picking up new stickers; UX of the dialog is confusing — [Issue #644](https://github.com/WhatsApp/stickers/issues/644); similar reports in [Issue #1060](https://github.com/WhatsApp/stickers/issues/1060) (open as of late 2024)

### Inferences
- Do not change pack `identifier` to force an “update”; that creates a different pack identity.
- Dynamic packs must also refresh ContentProvider UriMatcher registrations / notify resolver if paths change at runtime (sample registers asset URIs in `onCreate` only).

### Gaps
- Exact WhatsApp client behavior for when cache refresh happens without user re-adding is not fully specified; some open issues claim bumps alone do not refresh.

## Consumer “create sticker” in WhatsApp vs third-party sticker apps

### Takeaway
**In-app consumer creation** (rolled out broadly around April 2025 per Meta Help Center / press) lets end users make stickers/packs inside WhatsApp from photos and share packs in chats. **Third-party sticker apps** are separate store apps that publish curated/animated packs via the official ContentProvider (Android) or pasteboard (iOS) APIs so many users can import the same branded pack.

### Cited Findings
- Official third-party path: package stickers in an Android/iOS app and use WhatsApp’s sticker APIs — [WhatsApp/stickers README](https://github.com/WhatsApp/stickers/blob/main/README.md)
- Consumer Help Center: create custom sticker from photo; create/add to sticker packs; share packs; static/animated size rules mirror third-party limits (100KB / 500KB, 512×512, ≤30 stickers) — [WhatsApp Help: create and share custom stickers](https://faq.whatsapp.com/1056840314992666/?cms_platform=android)
- Press (Apr 2025): custom sticker packs available on Android and iOS; organising and sharing whole packs without leaving WhatsApp — [Gadgets360](https://www.gadgets360.com/apps/news/whatsap-custom-sticker-pack-android-ios-rollout-8193930)
- Third-party still needed for advanced editing, animated pack publishing as an app product, Play/App Store distribution discovery (`WAStickerApps` / `WAStickers`), and publisher branding/store deep links — [WhatsApp/stickers](https://github.com/WhatsApp/stickers); secondary comparison coverage e.g. [rottenwifi overview](https://rottenwifi.com/best-whatsapp-sticker-maker-apps-for-creating-custom-sticker-packs/)

### Inferences
- Consumer feature replaces casual “sticker maker” use cases; third-party APIs remain the distribution channel for catalog-style sticker apps.
- Consumer packs are user-owned content inside WhatsApp; third-party packs are app-bound identities (`authority`+`id` on Android; imported payload on iOS).

### Gaps
- Official Meta developer docs beyond the GitHub repo / FAQ for how consumer packs interact with third-party whitelist APIs were not found.
- Whether third-party imported stickers can be added into consumer-created packs is unclear from official sources (press suggests limitations for platform stickers).

## Manifest / Info.plist requirements, queries, permissions, distribution

### Takeaway
Android needs an exported sticker ContentProvider with `com.whatsapp.sticker.READ`, unique `applicationId`, and (in practice) `<queries>` for WhatsApp packages. iOS needs `LSApplicationQueriesSchemes=whatsapp`, unique bundle id, and App Store keyword `WAStickers`. Play Store keyword `WAStickerApps`. Branding: avoid “WhatsApp” in app **name**; OK in description.

### Cited Findings
- Android provider: exported + enabled + `readPermission="com.whatsapp.sticker.READ"` — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Android distribution: publish via Play Store (or other mechanism); change launcher icon, `strings.xml` name, unique `applicationId`; keyword **`WAStickerApps`** in Play description for WhatsApp’s sticker-app search — [Android README – Submit your app](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Brand guidelines: strongly advise **not** using “WhatsApp” in app name / listing name field; OK in description with correct capitalization — [root README – Brand guidelines](https://github.com/WhatsApp/stickers/blob/main/README.md)
- iOS distribution: App Store; keyword **`WAStickers`** in App Store Connect keywords; do not use sample bundle id containing `WA.WAStickersThirdParty`; significantly modify UI — [iOS README – Submit your app](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md); [root README iOS notice](https://github.com/WhatsApp/stickers/blob/main/README.md)
- iOS `LSApplicationQueriesSchemes` must include `whatsapp` — [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Android package visibility `<queries>` for `com.whatsapp` / `com.whatsapp.w4b` required when targeting API 30+ per developer reports — [Issue #841](https://github.com/WhatsApp/stickers/issues/841); [Issue #833](https://github.com/WhatsApp/stickers/issues/833)
- Animated stickers globally enabled (Mar 2021): Android WhatsApp ≥ 2.21.3.19; iOS ≥ 2.21.31.2 — [Wiki Animated Stickers](https://github.com/WhatsApp/stickers/wiki/Animated-Stickers)
- Support contact listed: developer@support.whatsapp.com — [root README](https://github.com/WhatsApp/stickers/blob/main/README.md)

### Inferences
- FileProvider / storage permissions are **not** part of the official WhatsApp sticker interop contract; only needed if your app’s own architecture stores stickers on disk for the ContentProvider to serve.
- Play Store path is the primary Android discovery path WhatsApp documents; sideloading still works technically via the same Intent/provider contract.

### Gaps
- Official sample manifest content could not be reliably retrieved as XML in this pass.
- No Meta “WhatsApp Business Platform / Cloud API” developer doc replaces the GitHub stickers repo for this consumer-app integration (repo remains canonical).

## Common failure modes (validation errors WhatsApp / sample app show)

### Takeaway
Failures cluster around: WhatsApp missing/outdated, package visibility, wrong Intent id/authority, provider permission/export, and art/metadata validation (size, dimensions, emoji count, mixed animated/static, bad URLs). Android returns `validation_error` to the caller on cancel when validation fails.

### Cited Findings
- Sample catches `ActivityNotFoundException` → toast / “update WhatsApp” style messaging — [AddStickerPackActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/AddStickerPackActivity.java)
- `validation_error` Intent extra on `RESULT_CANCELED` — [AddStickerPackActivity.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/AddStickerPackActivity.java)
- Sample-side `StickerPackValidator` throws `IllegalStateException` with messages covering (non-exhaustive): empty/long identifier/name/publisher; invalid identifier characters; tray missing/too large/>50KB/out of dimension range; sticker count not in 3–30; emoji count 0 or >3; a11y text too long; static >100KB / animated >500KB; not 512×512; animated pack with non-animated webp or vice versa; frame duration <8ms; duration >10s; malformed or wrong-domain store/website URLs; invalid publisher email — [StickerPackValidator.java](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/app/src/main/java/com/example/samplestickerapp/StickerPackValidator.java)
- Community: missing `readPermission="com.whatsapp.sticker.READ"` → “problem with this sticker pack…”; also suggest `aaptOptions { noCompress "webp" }` — [Issue #104](https://github.com/WhatsApp/stickers/issues/104)
- Community: targetSdk 30 without `<queries>` → add-pack failures resembling outdated WhatsApp — [Issue #833](https://github.com/WhatsApp/stickers/issues/833); [Issue #841](https://github.com/WhatsApp/stickers/issues/841)
- Passing pack **name** as `sticker_pack_id` instead of **identifier** breaks add — [Issue #291](https://github.com/WhatsApp/stickers/issues/291)
- iOS: Xcode PNG optimizations can inflate size past limits; set PNG type to “Data” — [iOS README – Important note about PNG](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- iOS: using sample bundle identifier pattern causes fatal error / rejection risk — [Interoperability.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/Interoperability.swift)

### Inferences
- Always run local validation mirroring `StickerPackValidator` / `Limits.swift` before calling WhatsApp; WhatsApp will re-validate and surface opaque user errors.
- “Already added” after `image_data_version` bump is often expected whitelist behavior, not necessarily a failed update.

### Gaps
- Complete catalog of WhatsApp’s user-visible error strings is not published; developers rely on `validation_error` in debug and issue trackers.
- Unofficial docs listing `add_successful` / `already_added` result extras are useful but not confirmed in the official sample README.

## Android vs iOS differences (summary table for report writers)

### Takeaway
Same art limits and pack cardinality rules; completely different IPC: Android = long-lived ContentProvider + enable Intent + whitelist query; iOS = ephemeral pasteboard JSON + URL scheme, stickers copied into WhatsApp.

### Cited Findings
- Android IPC: ContentProvider + `ENABLE_STICKER_PACK` — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- iOS IPC: UIPasteboard UTI `net.whatsapp.third-party.sticker-pack` + `whatsapp://stickerPack` — [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md); [Interoperability.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/Interoperability.swift)
- Android can expose many packs via provider; iOS sends **one pack at a time** — [iOS README – Important notes](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Android already-added check exists; iOS official check does not — [Android README – Check if pack is added](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- iOS: uninstall sticker app after import OK; Android historically needed provider for serving (now WhatsApp caches; `avoid_cache` ignored since 2.25.9.78) — [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md); [Android README avoid_cache note](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Store discovery keywords: Play `WAStickerApps` vs App Store `WAStickers` — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- App Store policy pressure against “stickers-only” iOS apps; Android sample closer to shippable template — [root README](https://github.com/WhatsApp/stickers/blob/main/README.md)

### Inferences
- A cross-platform sticker product needs two integration stacks, not a shared IPC abstraction.
- Android Business (`com.whatsapp.w4b`) is first-class in the sample; iOS sample focuses on consumer `whatsapp://`.

### Gaps
- No official changelog entry in-repo specifically dated 2025–2026 beyond ongoing README notes (e.g. `avoid_cache` / WhatsApp 2.25.9.78). Consumer in-app sticker packs are documented in Help Center / press, not in the stickers GitHub API surface.
