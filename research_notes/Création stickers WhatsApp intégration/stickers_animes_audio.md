# WhatsApp animated stickers, Lottie/WebP rules, audio & advanced types (2024–2026)

## Official animated sticker specs (max size KB, duration, fps, loop)?

### Takeaway
Official third-party docs require animated stickers as multi-frame **animated WebP**, exactly **512×512**, **≤500 KB**, frames **≥8 ms** each (≈**≤125 fps** ceiling), total animation **≤10 seconds**; WhatsApp loops then **rests on the first frame**. No explicit preferred fps is published.

### Cited Findings
- Stickers must be exactly **512 × 512** pixels; format for Android third-party packs is **WebP**; each **animated** sticker must be **≤ 500 KB**; each **static** sticker **≤ 100 KB** — [WhatsApp/stickers Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- **Animated stickers must have frames with minimum duration of 8 ms. Animation duration should be ≤ 10 seconds total** — [WhatsApp/stickers Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); same wording in [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- iOS sample validation throws `.minFrameDurationTooShort` if min frame duration **&lt; 8 ms** and `.totalAnimationDurationTooLong` if total animation **&gt; 10 s**; size limits documented as **100 KB static / 500 KB animated** — [Sticker.swift](https://github.com/WhatsApp/stickers/blob/main/iOS/WAStickersThirdParty/Sticker.swift)
- Help Center upload rules: animated max **500 KB**; every sticker in the pack must be animated; up to **30** stickers; duration **≤ 10 seconds**; **512 × 512** — [WhatsApp FAQ: create/share custom stickers](https://faq.whatsapp.com/1056840314992666/?cms_platform=android&locale=en_US)
- Help Center static rules: max **100 KB**; every sticker static; up to **30**; **512 × 512** — [same FAQ](https://faq.whatsapp.com/1056840314992666/?cms_platform=android&locale=en_US)
- **“For animated stickers, the first frame should say it all — WhatsApp ends the animation on the first frame after looping”**; design so last→first is not jumpy (example: “Hi!” first frame shows full words) — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Pack metadata flag: `animated_sticker_pack` boolean **required for animated packs**, optional for static — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Pack size: **minimum 3**, **maximum 30** stickers per pack; Android sample: app may contain **1 to 10** packs — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Transparent background; recommended **8 px #FFFFFF** outer stroke for legibility on varied chat backgrounds — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Accessibility text max: **125** chars static, **255** chars animated — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Up to **3 emojis** per sticker for search/tagging — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Global animated-sticker import for third-party apps enabled worldwide from **24 March 2021** (Android ≥ 2.21.3.19, iOS ≥ 2.21.31.2) — [Animated Stickers wiki](https://github.com/WhatsApp/stickers/wiki/Animated-Stickers)
- WebP animation container: `VP8X` Animation flag bit, plus `ANIM` (loop count: **0 = infinite**) and `ANMF` frame chunks — [Google WebP RIFF container spec](https://developers.google.com/speed/webp/docs/riff_container)
- **Speculation / community (not official fps):** guides infer 8 ms ⇒ theoretical max **125 fps**, and recommend ~**12–15 fps** for size under 500 KB — [Charmotion specs guide](https://charmotion.app/guides/whatsapp-animated-sticker-pack-specs); [Sticko animated guide](https://sticko.app/guides/animated-whatsapp-stickers)

### Inferences
- Official docs constrain **min frame duration** and **total duration**, not a named “fps” target; practical fps is an encoder choice within those bounds.
- Loop behavior in-product: animation plays/loops during preview, then settles on **frame 1** as the resting chat image — matching the README “ends on the first frame after looping” wording.
- Effective hard ceilings for third-party animated stickers: **500 KB**, **10 s**, **≥8 ms/frame**, **512×512 animated WebP**.

### Gaps
- No official Meta document stating a recommended fps (e.g. 15 fps).
- Exact number of preview loops before resting on frame 1 is not quantified in the official README (only that it ends on the first frame after looping).
- FAQ art guide `https://faq.whatsapp.com/general/26000226` is linked from the README but returned empty content via fetch at research time; numeric limits above are confirmed from README + create/share FAQ.

---

## Must animated packs be all-animated or can packs mix static and animated?

### Takeaway
**No mixing:** each pack must be **either all static or all animated**, never both — stated identically in official third-party READMEs and WhatsApp Help Center.

### Cited Findings
- “Sticker packs must contain either static or animated stickers, **never a mix of both**” — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md); [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- Help Center: “Every sticker in the pack must be static…” / “Every sticker in the pack must be animated…” — [FAQ create/share](https://faq.whatsapp.com/1056840314992666/?cms_platform=android&locale=en_US)
- Animated packs must set `animated_sticker_pack: true` in `contents.json` — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)

### Inferences
- An app can ship multiple packs (Android sample: up to 10), some static and some animated, but **each pack** is homogeneous.
- Mixing would fail validation / import expectations encoded in the sample apps and FAQ wording.

### Gaps
- Exact client error strings when a mixed pack is submitted via ContentProvider were not pulled from source beyond the stated rule.

---

## Tray icon still static?

### Takeaway
**Yes.** The sticker picker/tray icon must remain a **static** image: **96 × 96 px**, **≤ 50 KB**.

### Cited Findings
- Sticker Picker/Tray Icon: image used to represent the pack in WhatsApp sticker picker/tray; “This image should be **static** and **96 × 96** pixels”; **Max file size of 50 KB** — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Same tray requirements appear in community compilations citing the README — [Charmotion](https://charmotion.app/guides/whatsapp-animated-sticker-pack-specs); [Sticko quick reference](https://sticko-app.github.io/whatsapp-sticker-resources/)

### Inferences
- Even for fully animated packs, the tray representation is intentionally non-animated for picker UI consistency.

### Gaps
- iOS README tray-icon paragraph was not re-fetched line-by-line in this pass; Android README is the clearest official citation for 96×96 / 50 KB / static.

---

## Tools Meta recommends for creating animated WebP?

### Takeaway
Official WhatsApp sticker READMEs recommend **cwebp**, **Sketch**, **Android Studio PNG→WebP**, a **Photoshop WebP plugin**, and **Squoosh** under “Converting to WebP,” but that section is oriented to general WebP export and does **not** name `gif2webp` or `ffmpeg` for multi-frame animation. Google’s **libwebp `gif2webp`** is the primary official Google tool for GIF→animated WebP; community pipelines commonly add **ffmpeg** / **img2webp**.

### Cited Findings
- Official converting tools listed: Sketch WebP export; Android Studio “convert to WebP” (uncheck skip transparency); Photoshop WebP plugin (uncheck Save Metadata; some users had issues — PNG then Android Studio suggested); **`cwebp` CLI**; **Squoosh** (Chrome Labs) — [Android README — Converting to WebP](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Size-reduction tips: optimize PNGs (ImageOptim/Pngyu) then convert; or lower WebP quality below 100% — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- Google documents **`gif2webp`** to convert GIF → WebP (lossy/lossless, `-q`, `-m`, loop compatibility, etc.) — [gif2webp docs](https://developers.google.com/speed/webp/docs/gif2webp)
- Community WhatsApp-oriented recipes: `gif2webp -lossy -q 70 -m 6 …`; ffmpeg for resize/pad/fps/trim to 512×512 animated WebP — [sticko-app conversion guide](https://sticko-app.github.io/whatsapp-sticker-resources/convert-images-to-webp) (**not** Meta official)
- Charmotion documents ffmpeg `libwebp_anim` with `-loop 0` for infinite loop and notes ffmpeg default loop **1** can make stickers play once — [Charmotion](https://charmotion.app/guides/whatsapp-animated-sticker-pack-specs) (**not** Meta official)

### Inferences
- Meta’s documented toolkit covers **static** WebP creation well; for **animated** WebP, creators practically rely on Google libwebp (`gif2webp` / `img2webp`) or ffmpeg even though those are not named in the WhatsApp README converting list.
- Android Studio’s convert-to-WebP flow is described for PNGs; it is not documented in the README as a multi-frame animation encoder.

### Gaps
- No official WhatsApp page with a recommended animated-WebP CLI recipe (fps, quality, loop flags).
- Whether Squoosh/Android Studio can reliably emit multi-frame animated WebP suitable for WhatsApp is not stated in the official README.

---

## Any Lottie support or only animated WebP?

### Takeaway
**Third-party sticker API: animated WebP only** (iOS also allows PNG for **static**). **First-party/in-app Lottie stickers exist** (notably official Sticker Store packs since mid-2024) but **are not opened to third-party apps** in the public stickers repo.

### Cited Findings
- Android: “Stickers must be in the **WebP** format” — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- iOS: stickers PNG or WebP; “**Animated stickers are supported in the WebP format only**” — [iOS README](https://github.com/WhatsApp/stickers/blob/main/iOS/README.md)
- WABetaInfo (Jun 2024): WhatsApp rolled out Lottie stickers via official Sticker Store pack **“I’m Just a Girl”** (BUCK); other packs remain WebP; “**they have not yet opened the ability for other developers to create their own Lottie stickers using third-party apps**” — [WABetaInfo Lottie article](https://wabetainfo.com/whatsapp-is-rolling-out-an-enhanced-sticker-experience-with-lottie-framework/)
- Gadgets360 corroborates Lottie framework stickers and the same first pack on stable Android/iOS — [Gadgets360](https://www.gadgets360.com/apps/news/whatsapp-dynamic-stickers-lottie-framework-new-sticker-pack-5957473)
- Unofficial reverse-engineering notes (2026): Lottie payload as `.was` ZIP with `animation/animation.json` (+ trust tokens); `isLottie` flag on sticker messages — [7ucg/whatsapp-docs WA_STICKERS.md](https://github.com/7ucg/whatsapp-docs/blob/main/WA_STICKERS.md) (**unofficial RE; treat cautiously**)

### Inferences
- For third-party pack apps (ContentProvider / iOS import API), ship **animated WebP**, not Lottie JSON.
- Lottie appears reserved for Meta/partner Sticker Store content with additional signing/trust packaging; not a documented public authoring path.

### Gaps
- No official Meta developer documentation describing Lottie sticker file layout, size limits, or third-party submission.
- Whether Lottie third-party support is still planned after 2024–2026 is unconfirmed in the official stickers repo.

---

## “Truly animated” vs wrapped/fake animation concepts?

### Takeaway
**Official WhatsApp docs do not use “truly animated” vs “wrapped/fake” terminology.** Related, documented or ecosystem concepts: (1) real multi-frame animated WebP (`VP8X` animation bit + `ANIM`/`ANMF`); (2) `animated_sticker_pack` + valid frame timing; (3) first-frame resting design; (4) unofficial bots needing `isAnimated=true` or else a multi-frame WebP plays as a still.

### Cited Findings
- Official requirement is multi-frame timing constraints on animated stickers (8 ms / 10 s) plus pack flag `animated_sticker_pack` — [Android README](https://github.com/WhatsApp/stickers/blob/main/Android/README.md)
- WebP animation is structurally defined by Animation flag and `ANIM`/`ANMF` chunks; `ANIM` must be ignored if Animation flag unset — [WebP RIFF container](https://developers.google.com/speed/webp/docs/riff_container)
- Unofficial messaging libraries: clients may only animate when `stickerMessage.isAnimated` is set, even if the WebP contains animation frames — [Baileys issue #2949](https://github.com/WhiskeySockets/Baileys/issues/2949); [evolution-api PR discussion](https://github.com/evolution-foundation/evolution-api/pull/2798) (**third-party bots, not WhatsApp sticker-pack API**)
- Community authoring guidance: static WebP exported by mistake, outdated clients, or data-saver can make animated stickers appear still; first frame is the intentional fallback — [Sticko animated guide](https://sticko.app/guides/animated-whatsapp-stickers)

### Inferences
- For official third-party packs, “real” animation means a compliant **animated WebP** inside an **all-animated** pack with correct durations — not a static WebP plus a boolean.
- “Fake animation” in bot/API circles usually means either (a) `isAnimated` set without real frames, or (b) real frames without the `isAnimated` flag — **outside** the documented sticker-pack ContentProvider path.
- Lottie vs WebP is a separate first-party quality tier (vector vs raster frames), not the same as “fake wrap.”

### Gaps
- No official Meta glossary defining “truly animated” / “wrapped animation.”
- Behavior of single-frame WebP marked as animated inside a third-party pack was not verified against WhatsApp client source.

---

## Audio stickers: does WhatsApp support them officially for third-party apps?

### Takeaway
**In-app sound stickers: yes (user-created inside WhatsApp, rolling out late 2026).** **Third-party sticker app API: not available yet** — Meta assignee on the official stickers repo says the API is on the roadmap and aimed for “the next few weeks” as of **9 Dec 2026**.

### Cited Findings
- Official GitHub issue response (WhatsApp sticker maintainer **omerfarukozturk**, 24 Nov 2026): “**This API isn't available yet for third party stickers, but it's on our roadmap.** We'll post an update here with details and requirements once it's ready.” — [WhatsApp/stickers#1163](https://github.com/WhatsApp/stickers/issues/1163)
- Same assignee (9 Dec 2026): “We're still working on this and **aim to make it available in the next few weeks**.” — [issue #1163](https://github.com/WhatsApp/stickers/issues/1163)
- Current third-party image types remain png/webp only in sample code — [Sticker.swift](https://github.com/WhatsApp/stickers/blob/main/iOS/WAStickersThirdParty/Sticker.swift); Android README has **no** audio fields in `contents.json`
- In-app feature (WABetaInfo, Nov 2026): create from video via sticker keyboard; add original audio, presets, imported file, or voice note; muted by default; tap audio icon to play; audio said to loop **three times** then stop; E2E encryption for sticker + audio — [WABetaInfo Android rollout](https://wabetainfo.com/whatsapp-is-rolling-out-new-sound-sticker-messages-on-android/)
- Compatible beta cited: Android **2.26.47.1** — [WABetaInfo](https://wabetainfo.com/whatsapp-is-rolling-out-new-sound-sticker-messages-on-android/)
- Press (9 Dec 2026): WhatsApp/@WhatsApp announced everyone can make sound stickers; gradual rollout; create from gallery video/photo + sound — [Expansión](https://expansion.mx/tecnologia/2026/12/09/whatsapp-activa-la-funcion-de-stickers-con-audio) citing WhatsApp X post; [CNBC TV18](https://www.cnbctv18.com/technology/whatsapp-introduces-sound-stickers-users-can-now-add-audio-to-animated-stickers-20051801.htm)
- Secondary reports: Web/Desktop creation and playback **not** available at launch (press/WABetaInfo secondary) — [Expansión](https://expansion.mx/tecnologia/2026/12/09/whatsapp-activa-la-funcion-de-stickers-con-audio); [iGeeksBlog](https://www.igeeksblog.com/whatsapp-sound-stickers-iphone-android/)
- **Unofficial / unconfirmed duration limits:** experimental-build reports of ~**10 s** audio on still stickers and ~**5 s** retained from video — [iGeeksBlog](https://www.igeeksblog.com/whatsapp-sound-stickers-iphone-android/); [Infobae](https://www.infobae.com/tecno/2026/11/25/stickers-con-audio-en-whatsapp-como-crear-imagenes-con-voz-y-sonidos-de-hasta-10-segundos/) — **not confirmed in official third-party docs**

### Inferences
- Product support for sound stickers is real for end users inside WhatsApp; pack developers cannot yet attach audio via the public stickers sample/API.
- When the third-party API ships, expect new fields/limits to be published on [issue #1163](https://github.com/WhatsApp/stickers/issues/1163) or the README — none are published yet (codec, max KB, duration).

### Gaps
- No official published third-party audio format, max duration, or max file size.
- No Meta engineering blog post with full sound-sticker technical spec found during this research pass (announcement primarily via in-app + X + press).
- Whether third-party audio will apply to static, animated, or both remains unanswered pending the API.

---

## Recent Meta announcements about sticker features (2024–2026)?

### Takeaway
Key public milestones: **animated WebP third-party** globally (2021 wiki); **Lottie first-party store stickers** (Jun 2024); **sound stickers** in-app rollout (Nov–Dec 2026) with **third-party audio API still pending**.

### Cited Findings
- **Mar 2021:** Animated sticker import enabled worldwide for third-party apps — [Animated Stickers wiki](https://github.com/WhatsApp/stickers/wiki/Animated-Stickers)
- **Jun 2024:** Lottie-enhanced stickers via official pack “I’m Just a Girl”; third-party Lottie authoring not opened — [WABetaInfo](https://wabetainfo.com/whatsapp-is-rolling-out-an-enhanced-sticker-experience-with-lottie-framework/); [Gadgets360](https://www.gadgets360.com/apps/news/whatsapp-dynamic-stickers-lottie-framework-new-sticker-pack-5957473)
- **Nov 2025–2026 beta → Dec 2026:** Sound sticker messages; create from video + audio options; tap-to-play; gradual global availability — [WABetaInfo Nov 25](https://wabetainfo.com/whatsapp-is-rolling-out-new-sound-sticker-messages-on-android/); [WABetaInfo Nov 29](https://wabetainfo.com/whatsapp-launches-sound-sticker-messages-on-android-and-ios/); [Expansión Dec 9](https://expansion.mx/tecnologia/2026/12/09/whatsapp-activa-la-funcion-de-stickers-con-audio)
- **Dec 2026 (developer channel):** Third-party sound-sticker API “on our roadmap,” aimed for coming weeks — [stickers#1163](https://github.com/WhatsApp/stickers/issues/1163)
- README still points Announcements → Animated Stickers wiki (2021 content) — [main README](https://github.com/WhatsApp/stickers/blob/main/README.md)

### Inferences
- Newest consumer-facing sticker innovation (sound) is ahead of the public developer API, similar to how Lottie shipped first-party before any third-party Lottie path.
- For a third-party sticker product in Dec 2026, ship **animated WebP packs** per README; treat audio/Lottie as **watch-list** features, not production APIs.

### Gaps
- No dedicated Meta Newsroom / WhatsApp Blog technical deep-dive found for sound stickers or Lottie authoring requirements.
- AI stickers / avatar stickers and other advanced types appear in unofficial RE notes but were not fully verified against official developer docs in this scoped pass.

---

## Quick reference table (official third-party where marked)

| Item | Static pack | Animated pack | Source tier |
| --- | --- | --- | --- |
| Format | WebP (Android); PNG or WebP (iOS) | **Animated WebP only** | Official README |
| Dimensions | 512×512 | 512×512 | Official |
| Max file size | ≤100 KB | ≤500 KB | Official |
| Min frame duration | — | ≥8 ms | Official |
| Max animation duration | — | ≤10 s | Official |
| Explicit fps | — | Not specified (8 ms ⇒ ≤125 fps ceiling) | Official / inferred |
| Pack mixing | All static | All animated | Official |
| Stickers per pack | 3–30 | 3–30 | Official |
| Tray icon | Static 96×96 ≤50 KB | Static 96×96 ≤50 KB | Official |
| Pack flag | optional | `animated_sticker_pack: true` required | Official |
| Accessibility text | ≤125 chars | ≤255 chars | Official |
| Lottie (third-party) | No | No | Official README silence + WABetaInfo |
| Audio (third-party API) | Not yet | Not yet | Official issue #1163 |
| Audio (in-app user create) | Supported in sound-sticker UI (rollout) | Supported | Product / press / WABetaInfo |

---

*Research compiled Dec 10, 2026. Prefer Official README/FAQ/issue citations over community guides; items labeled speculation, unofficial RE, or press-only are called out inline.*
