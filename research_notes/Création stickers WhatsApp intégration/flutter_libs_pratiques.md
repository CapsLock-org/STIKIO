# Flutter / Android — libs et pratiques stickers WhatsApp

## Which Flutter packages exist for WhatsApp stickers and what is their maintenance status (2024-2026)?

### Takeaway
The Flutter ecosystem is fragmented: most historic packages are abandoned (2020–2023), while `whatsapp_stickers_injector` (fork, animated support, pub.dev ~late 2025) is the most recently updated plugin; for a sticker *maker* like Stikio, a custom MethodChannel + ContentProvider remains more reliable than depending solely on a pub package.

### Cited Findings
- `whatsapp_stickers_injector` 1.2.0 is published on pub.dev and described as a fork of `whatsapp_stickers_plus` with updated Android build files; changelog 1.2.0 adds animated pack support (`animated_sticker_pack` ContentProvider column + iOS pasteboard), WebP header checks (512×512, ≤500 KB, frame ≥8 ms, ≤10 s), and all-static vs all-animated consistency. — [pub.dev/whatsapp_stickers_injector](https://pub.dev/packages/whatsapp_stickers_injector); [changelog](https://pub.dev/packages/whatsapp_stickers_injector/changelog)
- `whatsapp_stickers_plus` latest stable is 1.1.1, published ~4 years ago (Oct 2022); open PRs from Dec 2024 for Gradle/SDK 35 compatibility remain unmerged — effectively unmaintained for modern Flutter toolchains. — [pub.dev versions](https://pub.dev/packages/whatsapp_stickers_plus/versions); [GitHub PR #6](https://github.com/anderscheow/whatsapp_stickers_plus/pull/6)
- `whatsapp_stickers_exporter` 1.0.0 (Feb 2023) supports Android + iOS, static and animated packs from asset or file; author stated the older `applicazza/whatsapp_stickers` package was broken and unmaintained. No newer versions listed on pub.dev (~3 years). — [pub.dev versions](https://pub.dev/packages/whatsapp_stickers_exporter/versions); [GitHub star-39/whatsapp_stickers_exporter](https://github.com/star-39/whatsapp_stickers_exporter/); [issue #27](https://github.com/applicazza/whatsapp_stickers/issues/27)
- `whatsapp_stickers_handler` 0.5.0 published ~19 months ago; features dynamic add/update/delete of packs, image→WebP helpers via `flutter_image_compress` + `image`, and pack validation — closer to a maker-app API than asset-only plugins. — [pub.dev/whatsapp_stickers_handler](https://pub.dev/packages/whatsapp_stickers_handler)
- `flutter_whatsapp_stickers` 1.0.1+5 published ~5 years ago; Android-only, assets or “NonAssetContentProvider” dynamic mode; still referenced in 2025 FlutterFlow threads with build failures. — [pub.dev/flutter_whatsapp_stickers](https://pub.dev/packages/flutter_whatsapp_stickers); [FlutterFlow thread](https://community.flutterflow.io/ask-the-community/post/persistent-build-failure-custom-action-with-flutter-whatsapp-stickers-LvkqlswDI00DgiQ)
- Plugin usage pattern across maintained forks: tray = PNG; stickers = WebP; Android `aaptOptions { noCompress "webp" }` for asset packs; iOS `LSApplicationQueriesSchemes` → `whatsapp`. — [whatsapp_stickers_injector README](https://pub.dev/packages/whatsapp_stickers_injector); [whatsapp_stickers_exporter docs](https://pub.dev/documentation/whatsapp_stickers_exporter/latest/)

### Inferences
- For greenfield maker apps that already own file layout + validation, vendoring Official WhatsApp sample ContentProvider logic (as Stikio does) beats adopting a thin, under-tested pub plugin that may lag Gradle/AGP.
- `whatsapp_stickers_handler` is the closest “maker” package (create/compress/validate + update pack), but age (~19 months) and low download volume warrant fork-or-replace risk assessment before adopting.
- Naming collisions (`Sticker` / `StickerPack` types) have broken FlutterFlow / app-state integrations — prefer namespaced models when wrapping any plugin.

### Gaps
- Exact calendar date of `whatsapp_stickers_injector` 1.2.0 publish (“37 days ago” / “26 days ago” in scrapes) was not pinned to an ISO date in fetched pages; treat as ~Nov–Dec 2025 relative to research time.
- No authoritative pub.dev “discontinued” flags were verified for every historic package beyond upload age and download counts.
- iOS behavior of `whatsapp_stickers_injector` animated path is explicitly “not tested on a device yet” per its changelog — production iOS readiness unclear.

---

## Typical architecture: Flutter UI + native Android ContentProvider?

### Takeaway
Ground truth is WhatsApp’s official sample: Flutter (or any UI) writes pack metadata + WebP/PNG files; a native exported `ContentProvider` with authority + `com.whatsapp.sticker.READ` serves `/metadata`, `/stickers`, `/stickers_asset`; Flutter triggers `com.whatsapp.intent.action.ENABLE_STICKER_PACK` via MethodChannel. FileProvider is a separate path used for *sharing files into a chat*, not for registering packs.

### Cited Findings
- Official flow: app exposes a ContentProvider (authority + pack identifier identify a pack); app sends an intent with authority, pack id, and name; user must explicitly confirm add; WhatsApp then remembers authority+id and loads stickers from the provider. — [WhatsApp/stickers Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- ContentProvider APIs: `/metadata`, `/metadata/<id>`, `/stickers/<id>`, `/stickers_asset/<id>/<file>`; provider must be exported/enabled with `android:readPermission="com.whatsapp.sticker.READ"`. — [Android README Advanced](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [StickerContentProvider.java](https://github.com/WhatsApp/stickers/blob/main/Android/app/src/main/java/com/example/samplestickerapp/StickerContentProvider.java)
- Sample loads assets via `AssetManager.openFd`; for files on internal storage WhatsApp maintainers accept implementing `openFile` / `openAssetFile` returning `ParcelFileDescriptor` / `AssetFileDescriptor` for the same URI shape. — [Android README “Expose files… through ContentProvider”](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [issue #65](https://github.com/WhatsApp/stickers/issues/65); [issue #204](https://github.com/WhatsApp/stickers/issues/204)
- Packs: 1–10 packs per app; each pack needs its own “Add to WhatsApp” affordance (no “add all”); 3–30 stickers; static XOR animated; exactly 512×512 WebP; static ≤100 KB, animated ≤500 KB; tray PNG 96×96 ≤50 KB; animated frame ≥8 ms, total ≤10 s; bump `image_data_version` when content changes. — [Android README sticker requirements](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Flutter plugins wrap the same pattern: Dart builds pack object → MethodChannel → native ContentProvider registration + ENABLE_STICKER_PACK intent; dynamic makers also write under app documents/`filesDir` and serve via `openFile`. — [whatsapp_stickers_handler](https://pub.dev/packages/whatsapp_stickers_handler); [whatsapp_stickers_exporter](https://pub.dev/documentation/whatsapp_stickers_exporter/latest/)
- MethodChannel extras used by WhatsApp: `sticker_pack_id`, `sticker_pack_authority`, `sticker_pack_name`; action `com.whatsapp.intent.action.ENABLE_STICKER_PACK`. — Official sample + Stikio `MainActivity.kt` alignment with [Android README Intent section](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)

### Inferences
- Recommended Flutter architecture for a maker: `path_provider`/`filesDir` for pack JSON + WebP → native ContentProvider reads that disk layout → MethodChannel for add/status/notifyChange; keep FileProvider only for `ACTION_SEND` share-to-chat.
- Authority must stay stable across app updates (`${applicationId}.stickercontentprovider` is the common convention); changing authority orphans packs already added in WhatsApp.
- After editing stickers, call `ContentResolver.notifyChange` on the metadata URI so WhatsApp refreshes cached packs when `image_data_version` changes.

### Gaps
- Official sample still centers on assets/`contents.json`; dynamic-file guidance is README snippets + GitHub issues, not a first-class sample module.
- Precise whitelist-check ContentProvider contract for “is pack installed” is implemented in community/sample code but not exhaustively documented in the fetched README excerpt.

---

## How to export Flutter canvas/widget to 512x512 WebP under size limits?

### Takeaway
Capture with `RepaintBoundary.toImage` / `PictureRecorder` at exactly 512 logical pixels (`pixelRatio: 1`), then encode WebP with `package:image` (`encodeWebP`, lossy + quality loop until ≤100 KB static / ≤500 KB animated); for animations, enforce ≥8 ms/frame and ≤10 s total — do not rely on Flutter’s PNG `toByteData` alone.

### Cited Findings
- WhatsApp mandates exactly 512×512 WebP; static ≤100 KB; animated ≤500 KB; frame duration ≥8 ms; animation ≤10 s; tray static 96×96 ≤50 KB; recommend ~8 px white stroke for legibility on varied chat backgrounds. — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [WhatsApp FAQ upload requirements](https://faq.whatsapp.com/1056840314992666/?cms_platform=android&locale=en_US)
- Flutter capture: `RenderRepaintBoundary.toImage({pixelRatio})` yields raw RGBA sized by logical size × pixelRatio; docs show PNG via `toByteData(ImageByteFormat.png)` — WebP requires a separate encoder. — [Flutter API toImage](https://api.flutter.dev/flutter/rendering/RenderRepaintBoundary/toImage.html)
- `package:image` `encodeWebP` defaults to lossless; for size limits pass `lossless: false` and tune `quality` / `method` / `alphaQuality`; lossless ignores quality alone. — [encodeWebP docs](https://pub.dev/documentation/image/latest/image/encodeWebP.html); [image Flutter interop notes](https://github.com/brendan-duncan/image/blob/main/doc/flutter.md)
- Animated WebP from Flutter widgets: community packages (e.g. `motion_exporter`) record RepaintBoundary RGBA frames and build VP8X/ANIM/ANMF containers; still need WhatsApp duration/size validation. — [KickNext/motion_exporter](https://github.com/KickNext/motion_exporter)
- Official size-reduction tips: optimize PNG then convert, or export WebP at quality &lt;100%; tools include Android Studio convert-to-WebP, `cwebp`, Squoosh. — [Android README Tips / Converting to WebP](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Maker-oriented plugins (`whatsapp_stickers_handler`) wrap scale/compress to WhatsApp limits using `flutter_image_compress` + `image`. — [whatsapp_stickers_handler](https://pub.dev/packages/whatsapp_stickers_handler)

### Inferences
- Practical pipeline: paint `CustomPainter` into a 512×512 `Picture` → `toImage` → raw RGBA → isolate `encodeWebP(lossy)` → while bytes &gt; limit, lower quality or reduce colors/outline complexity; for animated, subsample frames and clamp delays to ≥8 ms.
- Prefer painter/canvas WYSIWYG export over screenshotting on-screen widgets (device pixel ratio / insets easily produce non-512 outputs).
- Tray icon: downscale first sticker or dedicated compose to 96×96 PNG (not WebP) to match WhatsApp tray contract used by plugins and the sample.

### Gaps
- No single official Flutter sample from WhatsApp for WebP encoding; encoder choice (`image`, native libwebp, `flutter_image_compress`) is app-specific.
- Reliable animated WebP encoding quality/size tradeoffs under 500 KB for complex Flutter animations are under-documented in primary WhatsApp sources.

---

## Play Store policy notes for sticker apps?

### Takeaway
WhatsApp’s own guidance is the practical checklist: do **not** put “WhatsApp” in the app *title/name*; do mention WhatsApp in the *description*; include keyword **WAStickerApps**; stickers must be legal/authorized; Play Impersonation/IP policies still apply (logos, misleading “official” branding).

### Cited Findings
- “Strongly advised” not to use “WhatsApp” in app name or Play listing name field; OK in description; add keyword `WAStickerApps` so WhatsApp’s Play search surfaces sticker apps. — [WhatsApp/stickers Android README Submit](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [WhatsApp/stickers repo brand guidelines](https://github.com/whatsapp/stickers)
- Stickers must be “legal, authorized, and acceptable” per WhatsApp Terms. — [Android README Overview](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [whatsapp.com/legal terms](https://www.whatsapp.com/legal/#terms-of-service)
- Play Impersonation: apps must not imply authorization by another brand; careful with icons/titles/in-app elements. — [Play Console Impersonation](https://support.google.com/googleplay/android-developer/answer/9888374?hl=en)
- Play Intellectual Property: no unauthorized trademarks/logos; developers reported suspensions when sample “Add to WhatsApp” branding / WhatsApp marks were treated as trademark use. — [Play IP policy](https://support.google.com/googleplay/android-developer/answer/9888072?hl=en); [stickers issue #150](https://github.com/WhatsApp/stickers/issues/150)
- Brand spelling: use “WhatsApp” as brand with capital W and A, no space, when mentioning in description. — [WhatsApp/stickers brand note](https://github.com/whatsapp/stickers)

### Inferences
- Prefer a unique product name (e.g. Stikio) with description text “sticker packs for WhatsApp” + `WAStickerApps`; avoid green WhatsApp logo as launcher/icon or primary brand mark.
- User-generated content apps should plan moderation / ToS for copyrighted meme packs to reduce IP takedown risk under Play’s IP policy.

### Gaps
- No dedicated Google Play “sticker apps” policy page beyond general Impersonation/IP + WhatsApp’s README advice was found.
- Current (2026) App Store / iOS sticker distribution constraints for third-party WhatsApp sticker apps were not deeply researched in this note (Android-focused assignment).

---

## Common pitfalls when integrating from Flutter?

### Takeaway
Most production failures are contract mismatches: mixed static/animated packs, size/dimension violations, wrong tray format, AAPT compressing WebP assets, unstable ContentProvider authority, missing `image_data_version` bumps, and confusing FileProvider share with pack registration.

### Cited Findings
- Packs must not mix static and animated stickers; animated packs must set `animated_sticker_pack`; plugins that omit this column get “There’s a problem with the sticker pack”. — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [whatsapp_stickers_injector 1.2.0 changelog](https://pub.dev/packages/whatsapp_stickers_injector/changelog)
- Asset WebP compressed by AAPT unless `noCompress "webp"` — classic silent corruption for asset-based packs. — [whatsapp_stickers_injector Android notes](https://pub.dev/packages/whatsapp_stickers_injector)
- Dynamic storage: sample `openFd` only works for assets; makers must implement `openFile`/`openAssetFile` against `filesDir`. — [issue #204](https://github.com/WhatsApp/stickers/issues/204); [Android README fetchFile snippet](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Minimum 3 stickers / max 30; exposing incomplete packs causes WhatsApp rejection — providers often hide packs with &lt;3 stickers. — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- `avoid_cache` deprecated; as of WhatsApp 2.25.9.78 the flag is ignored and stickers are always cached — updates depend on `image_data_version`. — [Android README contents.json notes](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Abandoned plugins break on modern AGP/Kotlin/SDK 35; FlutterFlow users hit type-name collisions and missing package files across multiple sticker plugins. — [whatsapp_stickers_plus PR #6](https://github.com/anderscheow/whatsapp_stickers_plus/pull/6); [FlutterFlow post](https://community.flutterflow.io/ask-the-community/post/persistent-build-failure-custom-action-with-flutter-whatsapp-stickers-LvkqlswDI00DgiQ)
- iOS requires `whatsapp` in `LSApplicationQueriesSchemes` or can-install / open checks fail. — [exporter docs](https://pub.dev/documentation/whatsapp_stickers_exporter/latest/)
- Users must add packs one-by-one with explicit UI; do not auto-add all packs. — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)

### Inferences
- Validate on Dart side *before* launching WhatsApp (dimensions, bytes, emoji count ≤3, pack homogeneity) to avoid opaque WhatsApp error strings.
- Support both `com.whatsapp` and `com.whatsapp.w4b` with package targeting on the add intent.
- Keep sticker directory under app-private storage (`filesDir`), not cache, so OS cleanup does not break already-added packs.

### Gaps
- Exhaustive mapping of WhatsApp error codes returned to `onActivityResult` / MethodChannel across consumer vs Business apps was not collected from primary docs.
- Whether Play’s photo/video permissions policy affects gallery-based sticker makers beyond standard media permissions was not researched here.

---

## How does user-created sticker flow inside WhatsApp differ from app packs?

### Takeaway
In-app WhatsApp sticker maker (iOS 2024, Android rolled out later in 2024) creates personal stickers/packs inside WhatsApp without a third-party ContentProvider; third-party apps remain the distribution path for branded/multi-sticker packs installable by many users via Play + “Add to WhatsApp”. Telegram differs: BotFather/@Stickers + looser 512-on-one-side PNG/WebP, no Android ContentProvider requirement.

### Cited Findings
- WhatsApp Help: create sticker from photo in sticker tray → Create → edit (cutout, text, draw, overlay) → send; build packs via “Add to sticker pack”; share packs from tray; upload requirements still 512×512, static ≤100 KB / animated ≤500 KB, ≤30 stickers. — [WhatsApp Help Center](https://faq.whatsapp.com/1056840314992666/?cms_platform=android&locale=en_US)
- Custom sticker maker announced for iOS Jan 2024; Android Custom Sticker Maker called out as available in WhatsApp Blog Aug 14, 2024; also Meta AI stickers in some regions. — [TechCrunch](https://techcrunch.com/2024/01/11/whatsapp-is-rolling-out-an-in-app-tool-for-making-custom-stickers/); [WhatsApp Blog](https://blog.whatsapp.com/express-yourself-with-more-stickers)
- Third-party path: separate Android/iOS app on home screen; ContentProvider + explicit add intent; up to 10 packs per app; Play distribution + `WAStickerApps`. — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Telegram: in-app editor + `@Stickers` bot/mini-app; static stickers need one side exactly 512 px (other ≤512), PNG or WebP; developers can import via Bot API `uploadStickerFile` / create set — no WhatsApp-style ContentProvider. — [core.telegram.org/stickers](https://core.telegram.org/stickers); [uploadStickerFile](https://core.telegram.org/bots/api/methods/uploadstickerfile.md)

### Inferences
- Competitive positioning for maker apps: richer editing (animation, batch packs, AI cutout, tray branding, Business+consumer dual install) and shareable Play-distributed packs — not “create one sticker from a photo,” which WhatsApp now does natively.
- Exporting dual targets (WhatsApp 512×512 WebP pack vs Telegram PNG/@Stickers) is a product upsell, but Telegram needs a different publish pipeline (bot/API), not MethodChannel ContentProvider.

### Gaps
- Whether third-party apps can inject stickers into WhatsApp’s *personal* custom packs (vs only third-party authority packs) — no affirmative API found; assume no.
- Detailed feature parity of WhatsApp’s in-app animated sticker creation vs third-party animated WebP rules was not fully compared beyond shared size limits.

---

## Relevance to Stikio (local project inspection)

### Takeaway
Stikio already implements the recommended custom architecture (Flutter UI + MethodChannel `com.sonsticker/whatsapp` + `StickerContentProvider` on `filesDir/sticker_data` + FileProvider for chat share) and does **not** depend on pub WhatsApp sticker plugins — research mainly validates and documents patterns already present rather than suggesting a package migration.

### Cited Findings
- `pubspec.yaml` lists `path_provider`, `flutter_image_compress`, `image_picker`, `share_plus`, etc., but no `whatsapp_stickers_*` package. — local `pubspec.yaml`
- `WhatsAppService` MethodChannel methods: `getStickerDir`, `getWhatsAppApps`, `getPackStatus`, `addStickerPack`, `notifyPacksChanged`, `shareToWhatsApp`, plus ML Kit `segmentSubject` and video frame/audio helpers. — local `lib/services/whatsapp_service.dart`
- Native: `StickerContentProvider` reads `filesDir/sticker_data/contents.json` + per-pack WebP/tray; URI paths `metadata` / `stickers` / `stickers_asset`; hides packs with &lt;3 stickers; authority `${packageName}.stickercontentprovider`; `MainActivity` fires `ENABLE_STICKER_PACK` and uses FileProvider for share. — local `StickerContentProvider.kt`, `MainActivity.kt`, `AndroidManifest.xml`, `file_paths.xml`
- Rendering: `StickerRenderer` targets 512 / tray 96 / static 100 KB; `WebpAnimator` for animated ≤500 KB constraints; pack validator enforces 512×512 and static/animated homogeneity messaging in editor. — local `sticker_renderer.dart`, `webp_animator.dart`, `pack_validator.dart`, `editor_screen.dart`
- UX flow `publishPackFlow`: save → validate → choose WhatsApp vs Business → `addPack`; separate `sendStickerToChat` share path; models note third-party audio stickers are not in WhatsApp API. — local `whatsapp_flow.dart`, `sticker_models.dart`

### Inferences
- Highest-value external takeaways for Stikio: Play listing keyword `WAStickerApps` + naming/branding caution; keep watching official README for contract changes (`avoid_cache` deprecation pattern); optional iOS would need pasteboard/sticker API path separate from current Android-only `supported` gate.
- Adopting `whatsapp_stickers_injector` would likely be a regression vs Stikio’s richer dynamic provider, Business dual-target, notifyChange, and validation stack.

### Gaps
- This inspection was read-only and did not execute WhatsApp add-pack E2E on a device; runtime pitfalls specific to current Stikio builds are out of scope.
- Full iOS readiness of Stikio was not assessed beyond `WhatsAppService.supported => Platform.isAndroid`.
