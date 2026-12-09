# Specs officielles stickers WhatsApp (static + animated)

Notes de recherche — sources prioritaires Meta/WhatsApp. Date de collecte : **2026-03-10**. Les FAQ Help Center portent un copyright « © 2026 WhatsApp ». Les constantes code citées viennent du dépôt officiel `WhatsApp/stickers` (branch `main` / raw GitHub au moment de la collecte).

---

## What are the exact official requirements for static stickers (WebP size, dimensions, transparency)?

### Takeaway
Static stickers must be **exactly 512×512**, **transparent background**, **≤ 100 KB**, and **WebP on Android** (PNG or WebP allowed as source assets on iOS sample; WhatsApp import path still expects WebP for sticker `image_data`). Packs cannot mix static and animated stickers.

### Cited Findings
- « A sticker is an image that has a transparent background and can be sent in a WhatsApp chat » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); same wording in [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- « Stickers must be exactly 512 x 512 pixels » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md); Help Center design FAQ: « Stickers must be exactly 512x512 pixels » — [How to design custom stickers](https://faq.whatsapp.com/4148445205479237/?cms_platform=android).
- Code constants: `ImageDimensions = 512×512`, `MaxStaticStickerFileSize = 100 * 1024` — [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift).
- Android sample: « Stickers must be in the WebP format » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).
- iOS sample: « Stickers must be either in PNG or the WebP format. Animated stickers are supported in the WebP format only » — [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- iOS pasteboard JSON note: « `image_data` uses WebP data » (Base64 WebP), while tray uses PNG — [iOS README API docs](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- File size: « Each static sticker must be less than or equal to 100KB » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); Help Center: « Each sticker must be less than 100 KB » / « Max sticker size = 100KB » — [design FAQ](https://faq.whatsapp.com/4148445205479237/?cms_platform=android); [create & share FAQ](https://faq.whatsapp.com/1056840314992666/?cms_platform=android).
- Cloud API Supported Sticker Formats table: Static sticker → `.webp` / `image/webp` / **100 KB** — [Meta Cloud API sticker messages](https://developers.facebook.com/docs/whatsapp/cloud-api/messages/sticker-messages) (page noted updated Nov 3, 2025 in search index).
- Recommendation (not hard limit): « we recommend you add a 8px #FFFFFF stroke to the outside of each sticker » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).
- Help Center design FAQ also recommends « a 16-pixel margin between the sticker image and the edge of the 512x512 pixel canvas » — [How to design custom stickers](https://faq.whatsapp.com/4148445205479237/?cms_platform=android).
- « Sticker packs must contain either static or animated stickers, never a mix of both » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); consumer FAQ: « Every sticker in the pack must be static » — [create & share FAQ](https://faq.whatsapp.com/1056840314992666/?cms_platform=android).
- Size-reduction guidance: « many of the stickers provided within WhatsApp are around 15KB each » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).

### Inferences
- For third-party **Android** sticker apps and Cloud API outbound stickers, treat **WebP + 512×512 + ≤100 KB + alpha** as the enforceable static contract.
- On **iOS sample apps**, PNG assets may be validated/bundled, but the WhatsApp handoff format for sticker bytes is WebP; do not ship PNG-only into the pasteboard `image_data` field.
- White 8 px stroke and 16 px margin are design recommendations for legibility, not listed as rejection criteria in the same bullet lists as dimensions/size.

### Gaps
- Official FAQ URL historically referenced as `https://faq.whatsapp.com/general/26000226` (PSD sample) redirected/empty on fetch during this research; equivalent content appears under [4148445205479237](https://faq.whatsapp.com/4148445205479237/?cms_platform=android). Exact PSD download URL not retrieved in this pass.
- Cloud API docs page timed out on full fetch; MIME/size table taken from search extract of the same Meta URL — confirm live page if implementing API sending.

---

## What are tray icon requirements?

### Takeaway
Every pack needs a **static** tray/picker icon at **96×96**, **≤ 50 KB**. It must not be animated even if the pack is animated.

### Cited Findings
- « Provide an image that will be used to represent your sticker pack in the WhatsApp sticker picker/tray »; « This image should be static and 96 x 96 pixels »; « Max file size of 50KB » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); identical in [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- Help Center: « This image should be 96x96 pixels and must be less than 50 KB » — [How to design custom stickers](https://faq.whatsapp.com/4148445205479237/?cms_platform=android).
- Code: `TrayImageDimensions = 96×96`, `MaxTrayImageFileSize = 50 * 1024` — [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift).
- iOS `StickerPack` init documents throws: `.imageTooBig` if tray > 50KB; `.incorrectImageSize` if not allowed size; `.animatedImagesNotSupported` if tray is animated; `.unsupportedImageFormat` if tray not png/webp — [StickerPack.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/StickerPack.swift).
- iOS pasteboard JSON: « `tray_image` uses PNG data whereas `image_data` uses WebP data » — [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).

### Inferences
- Tray icon is a separate asset from stickers; shrinking a 512 sticker to 96 is not prescribed by Meta and is generally a poor design practice (secondary commentary), but official docs only mandate dimensions/size/static.
- For Android `contents.json`, field is typically `tray_image_file` pointing at a PNG in assets (per sample README workflow).

### Gaps
- Consumer in-app pack creation FAQ does not restate tray-icon rules for packs built inside WhatsApp UI — tray requirements are documented primarily for third-party/design pipelines.

---

## How many stickers per pack (min/max)? What about pack identifier, name, publisher?

### Takeaway
Third-party packs: **3–30 stickers**, Android apps **1–10 packs**, each pack with unique `identifier`, `name`, and `publisher` (each **≤ 128 chars**). Consumer FAQ states **up to 30** stickers but does not restate the minimum of 3.

### Cited Findings
- « Each sticker pack must have a minimum of 3 stickers and a maximum of 30 stickers » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- Constants: `MinStickersPerPack = 3`, `MaxStickersPerPack = 30`, `MaxCharLimit128 = 128` — [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift).
- Android only: « Your app can contain anywhere from 1 to 10 packs »; users must add packs one-by-one; « do not try to create "add all packs" operations » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md). iOS README repeats one-by-one UX but does not quote the « 1 to 10 packs » app limit.
- Pack metadata (Android `contents.json` / iOS `sticker_packs.wasticker`):
  - `name`: 128 characters max
  - `publisher`: 128 characters max
  - `identifier`: unique; alphanumeric `a-z A-Z 0-9` plus `_`, `-`, `.`, space; **less than 128 characters**
  - `image_data_version` (Android): update when stickers/tray change so WhatsApp refreshes content
  - `animated_sticker_pack`: required for animated packs; optional for static
  — [Android README § Modifying the contents.json file](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); [iOS README § Modifying the sticker_packs.wasticker file](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- Optional pack/app links: `android_play_store_link`, `ios_app_store_link`, `publisher_website`, `privacy_policy_website`, `license_agreement_website` — must start with `http` or `https` — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).
- Android ContentProvider model: sticker pack identified by **authority + identifier** — [Android README Advanced development](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).
- Consumer upload FAQ: static pack « up to 30 stickers »; animated « share up to 30 stickers in a pack » — no minimum stated — [create & share FAQ](https://faq.whatsapp.com/1056840314992666/?cms_platform=android).
- Brand/naming for apps: strongly advised **not** to use « WhatsApp » in app name; OK in description; capitalize « WhatsApp »; Play Store keyword **`WAStickerApps`**; App Store keyword **`WAStickers`** — [root README](https://raw.githubusercontent.com/WhatsApp/stickers/main/README.md); [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).

### Inferences
- Treat **min 3 / max 30** as the authoritative third-party validation rule (enforced in sample Limits code). Consumer UI may allow smaller packs; that is a different product path.
- Never change `identifier` after release if you want WhatsApp to treat updates as the same pack; bump `image_data_version` instead (Android docs).

### Gaps
- iOS docs do not explicitly restate the Android « 1–10 packs per app » limit; unclear if iOS has the same soft/hard cap.
- No primary-source quote found that consumer-created packs require `identifier`/`publisher` fields analogous to third-party apps.

---

## What emoji tagging rules exist?

### Takeaway
Third-party packs: **1–3 emoji tags per sticker** (required on Android README; historically made mandatory). Tags power search/categories; Meta publishes recommended emoji lists by emotion. Accessibility text is separate and optional (125/255 char limits).

### Cited Findings
- Android: « `emojis` (required): Add up to a maximum of three emoji for each sticker file » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).
- iOS: « `emojis` (optional): You can add up to a maximum of three emoji for each sticker file » — [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md). **Platform wording conflict:** Android says required; iOS README still says optional.
- Wiki announcement (May 9, 2020): « I have just made it a requirement for each sticker to be associated with at least one emoji, you can specify 3 at the most » — [Please put at least one emoji for each sticker](https://github.com/WhatsApp/stickers/wiki/Please-put-at-least-one-emoji-for-each-sticker).
- Wiki (Dec 18, 2020): tag accurately with **1–3 emojis**; lists recommended emoji for Love, Happy, Sad, Angry, Celebrate (Greet section heading present but emoji list incomplete/empty in rendered wiki fetch) — [Tag your stickers with Emojis](https://github.com/WhatsApp/stickers/wiki/Tag-your-stickers-with-Emojis).
- Code: `MaxEmojisCount = 3` — [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift); sample throws `.tooManyEmojis` — [StickerPackManager.swift](https://github.com/WhatsApp/stickers/blob/master/iOS/WAStickersThirdParty/StickerPackManager.swift).
- `accessibility_text` (optional): max **125** chars static, **255** animated; write US English present tense; no emoji in the accessibility string; guidance list in READMEs — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); announced Dec 5, 2024 — [Accessibility labels for stickers wiki](https://github.com/WhatsApp/stickers/wiki/Accessibility-labels-for-stickers).
- Constants: `MaxStaticStickerAccessibilityTextCharLimit = 125`, `MaxAnimatedStickerAccessibilityTextCharLimit = 255` — [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift).

### Inferences
- For Android third-party apps, plan on **mandatory 1–3 emoji tags**; iOS README lagging « optional » wording should not be relied on if aligning with Android + wiki requirement.
- Emotion-category emoji lists are recommendations for discoverability, not an exclusive allowlist (docs say « please use these emojis to tag » for categories, while general guidance also allows subject emoji like 🍕).

### Gaps
- Consumer create-from-photo / in-app pack FAQs do not document emoji tagging requirements.
- Greet category emoji list appears truncated/empty on the wiki page fetch; cannot cite a complete official Greet set from this pass.

---

## What does Meta's official sticker sample/docs say (WhatsApp Stickers GitHub: WhatsApp/stickers)?

### Takeaway
`WhatsApp/stickers` is the canonical sample + API for **third-party sticker pack apps** on Android/iOS. It encodes hard limits in README + `Limits.swift`, documents `contents.json` / `.wasticker` metadata, ContentProvider/pasteboard import, animated WebP rules, and Play/App Store listing keywords.

### Cited Findings
- Root purpose: « iOS and Android sample apps and API for creating third party sticker packs for WhatsApp » — [README](https://raw.githubusercontent.com/WhatsApp/stickers/main/README.md).
- Points to platform READMEs and FAQ `https://faq.whatsapp.com/general/26000226` — [README](https://raw.githubusercontent.com/WhatsApp/stickers/main/README.md).
- **Animated sticker constraints** (both READMEs):
  - Animated sticker file ≤ **500 KB**
  - Frame duration ≥ **8 ms**
  - Total animation duration ≤ **10 seconds**
  - First frame should be the complete readable state (« first frame should say it all »); WhatsApp ends on first frame after looping
  — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md); [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- Code mirrors: `MaxAnimatedStickerFileSize = 500 * 1024`, `MinAnimatedStickerFrameDurationMS = 8`, `MaxAnimatedStickerTotalDurationMS = 10000` — [Limits.swift](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/WAStickersThirdParty/Limits.swift).
- Animated stickers globally enabled Mar 2021 (Android ≥ 2.21.3.19, iOS ≥ 2.21.31.2) — [Animated Stickers wiki](https://github.com/WhatsApp/stickers/wiki/Animated-Stickers).
- Android advanced: apps expose packs via `ContentProvider`; WhatsApp fetches metadata + files; pack ID = authority + identifier — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).
- iOS import: copy JSON to pasteboard, open `whatsapp://stickerPack`; only **one pack at a time** — [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- iOS App Store notice: sample UI must not be submitted as-is; Apple prefers apps with more than sticker-export-only functionality — [README](https://raw.githubusercontent.com/WhatsApp/stickers/main/README.md); [iOS README](https://raw.githubusercontent.com/WhatsApp/stickers/main/iOS/README.md).
- Support contact listed: `developer@support.whatsapp.com` — [README](https://raw.githubusercontent.com/WhatsApp/stickers/main/README.md).
- Deprecated field: « `avoid_cache`. As of version **2.25.9.78** WhatsApp will ignore this flag and always cache stickers » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).

### Inferences
- Implementing validation for a sticker maker/app should copy `Limits.swift` numbers as the authoritative checklist.
- Sample apps are documentation-as-code: if README and Limits disagree, prefer Limits + WhatsApp client rejection behavior, but in current main they align.

### Gaps
- Full enumeration of Android `ContentFileParser` / validator error strings not re-fetched line-by-line in this pass (Limits + READMEs cover the numeric rules).
- Root README still links old FAQ path `26000226` / `26000227`; Help Center now surfaces newer article IDs for similar content.

---

## Are there differences for consumer creation vs third-party sticker apps?

### Takeaway
Yes. **Third-party apps** use the GitHub sample/API (WebP packs, ContentProvider/pasteboard, metadata JSON, emoji tags, tray icon, 3–30 stickers, 1–10 packs on Android). **Consumers** create stickers inside WhatsApp (photo → sticker, packs, share/upload) with overlapping image size limits but thinner published metadata rules. **Cloud API** businesses send individual WebP sticker messages (100/500 KB), not pack-install flows. A separate **WhatsApp Stickers** consumer app is also rolling out.

### Cited Findings
- Third-party path: package stickers in Android/iOS apps distributed via stores; users add packs into WhatsApp tray — [README](https://raw.githubusercontent.com/WhatsApp/stickers/main/README.md).
- Consumer path: create sticker from photo, build packs, add stickers, upload/share packs — [How to create and share custom stickers and sticker packs](https://faq.whatsapp.com/1056840314992666/?cms_platform=android). Upload limits restated: static ≤100KB / ≤30 stickers / 512×512; animated ≤500KB / ≤30 / ≤10s / 512×512.
- Design FAQ for packaging in Play Store apps still points developers to sample README requirements (transparent, 512, &lt;100KB, tray 96/50KB) — [How to design custom stickers](https://faq.whatsapp.com/4148445205479237/?cms_platform=android).
- AI stickers (consumer/Meta): generate from text prompt; limited countries/languages (English, Indonesian, Portuguese, Spanish noted) — [About AI stickers](https://faq.whatsapp.com/248981301415522).
- WhatsApp Stickers app (separate Android/iOS app by WhatsApp) for browsing/creating packs; packs must follow Sticker Guidelines — [About the WhatsApp Stickers app](https://faq.whatsapp.com/1889341082809248).
- Business Cloud API: send sticker messages as `image/webp`; static max 100 KB, animated max 500 KB — [Cloud API sticker messages](https://developers.facebook.com/docs/whatsapp/cloud-api/messages/sticker-messages). This is message media, not third-party pack installation.

### Inferences
- Shared core media constraints (512 canvas, 100/500 KB, no mixing static/animated in a pack, 10s animated) appear across consumer FAQ + third-party README + Cloud API.
- Pack authoring extras (identifier, publisher, emoji arrays, accessibility_text, tray icon file, ContentProvider, `image_data_version`) are third-party-app concerns.
- Consumer FAQ omits WebP/MIME, min-3 stickers, emoji tags, and tray specs in the upload section — either enforced silently, handled by WhatsApp UI conversion, or simply undocumented for consumers.

### Gaps
- Official « Sticker Guidelines » document referenced by the WhatsApp Stickers app FAQ was not retrieved as a standalone page with URL in this pass.
- FAQ « About creating stickers packs for WhatsApp » (`808396060367761`) returned empty content on fetch.
- No primary Meta page clearly mapping WAStickerApps maker apps vs in-WhatsApp creation vs Cloud API into one comparison table.

---

## Any recent changes as of 2025-2026?

### Takeaway
Documented recent official changes: **accessibility_text** (announced Dec 2024); **`avoid_cache` deprecated** as of WhatsApp Android **2.25.9.78** (always cache; omit the flag). Core 512/100KB/500KB/3–30 rules appear unchanged. Help Center pages show © 2026. No evidence found of a 2025–2026 change to base canvas or file-size caps.

### Cited Findings
- Accessibility labels wiki dated **Dec 5, 2024** — [Accessibility labels for stickers](https://github.com/WhatsApp/stickers/wiki/Accessibility-labels-for-stickers); detailed writing rules now in Android/iOS READMEs.
- « The following fields are *deprecated*: `avoid_cache`. As of version **2.25.9.78** WhatsApp will ignore this flag and always cache stickers » — [Android README](https://raw.githubusercontent.com/WhatsApp/stickers/main/Android/README.md).
- Developer discussion Apr 2025 around packs disappearing after WA 2.25.9.78; Meta engineer comment about reverting a buggy change while still planning to deprecate `avoid_cache` and move to permanent in-WhatsApp storage — [GitHub issue #1089](https://github.com/WhatsApp/stickers/issues/1089) (primary Meta commentary in-thread, but issue-thread context — treat as operational note, not a stable API guarantee).
- Help Center design/create pages display « © 2026 WhatsApp » — [design FAQ](https://faq.whatsapp.com/4148445205479237/?cms_platform=android); [create & share FAQ](https://faq.whatsapp.com/1056840314992666/?cms_platform=android).
- Cloud API sticker messages documentation indexed as updated **Nov 3, 2025**, still listing WebP 100 KB / 500 KB — [Cloud API sticker messages](https://developers.facebook.com/docs/whatsapp/cloud-api/messages/sticker-messages).
- Older still-relevant milestones: emoji required ≥1 (May 2020 wiki); animated stickers global (Mar 2021 wiki); `image_data_version` introduced in sample v1.0 — [releases](https://github.com/WhatsApp/stickers/releases).

### Inferences
- For 2025–2026 integration work: implement `accessibility_text`, stop relying on `avoid_cache`, keep bumping `image_data_version` on asset changes; do not expect new dimension/size numbers unless WhatsApp publishes them.
- Consumer AI stickers and WhatsApp Stickers app are product expansions around the same media constraints, not replacements of the third-party pack API.

### Gaps
- No dated official changelog entry found that revises 512×512, 100/500 KB, or 3–30 after 2024.
- Long-term replacement for `avoid_cache` (« permanent storage within WhatsApp ») is described in issue commentary as work in progress — final developer migration docs not located as a dedicated README section beyond deprecation note.
- Exact publication date of current Help Center articles beyond © 2026 footer not available from fetches.

---

## Quick reference table (sourced)

| Constraint | Static | Animated | Source |
|---|---|---|---|
| Canvas | 512×512 | 512×512 | GitHub READMEs, FAQ, Limits.swift |
| Format (Android apps / Cloud API) | WebP | Animated WebP | Android README, Cloud API |
| Format (iOS sample assets) | PNG or WebP | WebP only | iOS README |
| Max file size | ≤ 100 KB | ≤ 500 KB | READMEs, FAQ, Limits.swift, Cloud API |
| Min frame duration | — | ≥ 8 ms | READMEs, Limits.swift |
| Max duration | — | ≤ 10 s | READMEs, FAQ, Limits.swift |
| Mix in one pack | No | No | READMEs, FAQ |
| Stickers / pack | 3–30 (3rd-party) | 3–30 (3rd-party); FAQ says up to 30 | READMEs vs consumer FAQ |
| Tray icon | 96×96 static ≤50 KB | same (still static) | READMEs, FAQ, Limits.swift |
| Emoji tags | 1–3 (Android required) | 1–3 | README + wiki |
| Name / publisher / identifier | ≤128 chars | ≤128 | READMEs, Limits.swift |
| accessibility_text | ≤125 chars | ≤255 chars | READMEs, Limits.swift, wiki Dec 2024 |
| Packs per Android app | 1–10 | 1–10 | Android README |
| Transparency | Required | Required (transparent bg) | READMEs, design FAQ |
