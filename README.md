# Eros-FE
English | [简体中文](./README_cn.md)

A cross-platform unofficial E-Hentai / ExHentai client built with Flutter, natively supporting **iOS / iPadOS / Android / macOS / Windows** (with adaptive multi-pane layouts for tablets, desktops, and foldables).

This repository is a deeply reworked personal fork of [erosTeam/eros_fe](https://github.com/erosTeam/eros_fe). The `custom` branch systematically rebuilds the app around a modern Liquid Glass design system, native multi-platform interactions, built-in Direct Connection (SNI bypass / DoH), end-to-end favorites & gallery management, account assets & quota UX, and dual-channel automated releases.

- **Current Stable Release:** [`v1.14.0`](https://github.com/boitar/eros_fe/releases/latest)
- **Latest Nightly Build:** [GitHub Releases](https://github.com/boitar/eros_fe/releases) (switch channels anytime in **Settings › About**)
- **iOS Bundle ID:** `cn.honjow.fehv`

## Screenshots

Captured on the iOS 27.1 iPhone Duo Simulator with the dark Graphite theme. All galleries shown are
in the Non-H category.

### Closed (outer display)

| Home (large waterfall cards) | Search | Gallery detail |
| :---: | :---: | :---: |
| <img width="220" src="./screenshot/outer-home.png"> | <img width="220" src="./screenshot/outer-search.png"> | <img width="220" src="./screenshot/outer-detail.png"> |
| **Thumbnails** | **Reader** | **Settings** |
| <img width="220" src="./screenshot/outer-thumbnails.png"> | <img width="220" src="./screenshot/outer-reader.png"> | <img width="220" src="./screenshot/outer-settings.png"> |
| **Site settings and Cloudflare verification** | | |
| <img width="220" src="./screenshot/outer-site.png"> | | |

### Open (inner display)

When opened, the app switches to two panes: the list or settings home on the left, and the gallery
detail or a settings page on the right. The reader shows two pages side by side when there is room.
The native vertical bars sit on the right edge.

| Home with gallery detail (two panes) |
| :---: |
| <img width="720" src="./screenshot/inner-split.png"> |
| **Two-page reader with thumbnail strip** |
| <img width="720" src="./screenshot/inner-reader.png"> |
| **Settings (two panes)** |
| <img width="720" src="./screenshot/inner-settings.png"> |

## Enhancements over upstream

**Cross-platform visual & material system**
- Unified Light, Graphite (with fine grain texture), and Pure Black canvases plus increased-contrast variants; three-way material switching (**Liquid Glass / Frosted Glass / Glass Off**) with automatic high-legibility opaque card fallbacks when system Reduce Transparency or High Contrast is enabled.
- Four-mode multi-appearance app icons (**Auto / Light / Dark / Classic Purple**) across iOS, macOS, Android, and Windows.
- Large waterfall cards with continuous corners, category capsules, pinned watched tags in My Tags colors, and 5-step width-adaptive card sizing; all newly added UI ships with 6-language localizations (Simplified Chinese, Traditional Chinese, English, Japanese, Korean, and Russian).

**Cross-platform native interactions & adaptive layouts**
- **iOS / iPadOS & Foldables:** iOS 27.1+ native navigation shell with hinge-aware two-pane layouts, vertical/horizontal foldable-crease sheet avoidance, floating spring-animated card context menus, and native Core Haptics feedback.
- **Android:** Dual glass (home search capsule, gallery detail bottom bar, glass reader, large-screen navigation rail) and solid Material 3 themes, Android 16 style settings home, and predictive Back.
- **macOS & Windows:** Desktop three-pane floating-island layout, sidebar navigation and custom group management, card hover actions, right-click menus, keyboard shortcuts, two-pane settings, and a desktop reader (layout switcher, thumbnail sidebar, wheel paging, Ctrl+wheel zoom, F for full screen); macOS 26+ integrates native AppKit Liquid Glass.

**Direct Connection, authentication & security isolation**
- Built-in zero-dependency **Direct Connection (SNI Bypass & DoH)**: replaces legacy domain-fronting and removes global TLS verification bypass, keeping full HTTPS certificate & hostname validation across **Standard** (default, zero intrusion for Surge / Clash / VPN), **Enhanced**, and **Compatibility** modes—complete with proxy/Fake-IP conflict detection, daily-maintained DoH list sync & concurrent speed tests, and 4-node E-Hentai diagnostics.
- Redesigned cross-platform login screens, end-to-end Cloudflare verification loop, and 30-day session center; cookie-isolated GitHub API client for updates plus hardened cross-site redirect and cache credential boundaries.

**Account assets, image quota & daily login rewards**
- On-demand GP / Credits / Hath balances and Moderation Power on the Account screen with one-tap refresh, synced directly into the unified image quota sheet.
- Redesigned 3-state image quota accurately distinguishing **Account Quota**, **IP Unrestricted**, and **IP HD-Restricted**, paired with a dark scrollable reader 509 same-page reload flow and MPV 509 propagation.
- Automatic *Dawn of a New Day* daily login reward claiming, Settings home check-in status badge, unified top banner queue, manual forced forum avatar reload (with Cloudflare retry), and flicker-free pinned avatar bitmap caching.

**End-to-end favorites, gallery reading & downloads**
- **Favorites:** Tag (namespace / translated / regex / exclusion) and 10-category auto-routing **Favorite Rules**, multi-select/drag-select batch move (with undo) and removal, inline favorite notes with a 200-char editor, and scoped favorite search (`All / Title / Tag / Note`) with keyword highlights.
- **Galleries & Downloads:** Rebuilt gallery metadata page with collapsed-by-default on-demand **Gallery Statistics** (4-period rankings & interactive visit charts); unified version lineage sheet and crash-safe incremental updates for downloaded galleries; iOS background download keep-alive with live progress notifications, complete fix for the 1000× Dio timeout bug causing 0 B/s stalls, and automatic H@H node switching with missing-page auto-fill.

**Reader AI manga image translation**
- On-device manga bubble detection and Japanese OCR (native CoreML acceleration on Apple platforms, ONNX Runtime on Android / Windows; models download on demand rather than shipping in the installer), with seamless ink erasure, vertical/horizontal manga typesetting, dark-bubble color preservation, reading-order double-page reveal, and per-bubble inspection/manual editing.
- Supports offline Apple / Android ML Kit System Translation, Google Translate, free Bilibili `Index-Translate` (plain text only, never uploads original manga images), and custom OpenAI-compatible / DeepL APIs with keyless localhost/LAN endpoints and per-gallery pre-translation cost confirmation.

**Dual-channel updates & automated releases**
- Redesigned About page displaying build-time injected full SemVer version, release channel (`Stable` / `Nightly` / `Dev`), build number, and commit summary; in-app Stable / Nightly update checks, cold-start top banners, update detail sheets, and in-app download & install on Android, macOS (Sparkle 2), and Windows (Velopack).

## Release History

| Version | Date | Key Highlights |
| --- | --- | --- |
| [**v1.14.0**](https://github.com/boitar/eros_fe/releases/tag/v1.14.0) | 2027-01-02 | Launches the all-new Annual Reading Report (#54): instant offline aggregation & incremental cross-device cloud favorite sync, Darkroom editorial paper themes/3-level privacy & uncropped covers, 24-hour late-night dial & Top 5 core triggers offline commentary, physics pinball sync arena, Dec 20 – Jan 31 seasonal window, phone/iPhone Duo/tablet multi-form-factor layout & 3-mode high-res PNG export |
| [**v1.13.3**](https://github.com/boitar/eros_fe/releases/tag/v1.13.3) | 2026-12-29 | Fixes Android release on-device image translation first-inference crash & adds automated release package checks (Fixes #59, #60); unifies macOS app bundle/display name & menus as `Eros-FE` and fixes full-screen reader white top strip occlusion (Fixes #55, #56) |
| [**v1.13.2**](https://github.com/boitar/eros_fe/releases/tag/v1.13.2) | 2026-12-28 | Fixes repeated search text loss & stuck keyboard and adds full-screen back swipe in search (Fixes #44, #45, #49); fixes reader translate button hide toggle & adds Korean image translation (Fixes #46, #48); splits One-Step Favorite & Rule Favorite into independent settings (Fixes #47, #50) |
| [**v1.13.1**](https://github.com/boitar/eros_fe/releases/tag/v1.13.1) | 2026-12-25 | Full-screen right-swipe back for vertical reading, gallery details & all 4 sub-pages, shorter reader slide-out threshold with fling/reverse cancel (Fixes #39, #40); portrait favorite sheet & centered overlay safe-area and keyboard spacing fix (#41) |
| [**v1.13.0**](https://github.com/boitar/eros_fe/releases/tag/v1.13.0) | 2026-12-16 | Reader AI manga image translation (on-device detection/OCR, seamless erasure & vertical/horizontal typesetting, multi-provider & privacy controls, reading-order spreads, #38); raises Apple minimum OS to iOS/iPadOS 16.0+ & macOS 14.0+ (`v1.12.2` & `archive/v1.12-legacy-ios15` archived) |
| [**v1.12.2**](https://github.com/boitar/eros_fe/releases/tag/v1.12.2) | 2026-12-06 | In-app update download/install (Android / macOS / Windows), All Thumbnails pull-up continuation fix (#33), iOS status bar tap-to-top fix (#34), iPhone Duo group button safe-area fix & 4-stage gallery byline parsing |
| [**v1.12.0**](https://github.com/boitar/eros_fe/releases/tag/v1.12.0) | 2026-12-01 | Direct Connection (SNI bypass / DoH), account assets & 3-state image quota, daily login rewards, favorite rules/batch/notes, gallery info & lineage redesign, 0 B/s download stall fix, dual-channel updates, flicker-free avatars & iOS top-banner/search flicker fixes |
| [**v1.11.2**](https://github.com/boitar/eros_fe/releases/tag/v1.11.2) | 2026-11-26 | Mobile & narrow-window blank login fix, iOS background download keep-alive & notifications, initial gallery version lineage & incremental updates |
| [**v1.11.1**](https://github.com/boitar/eros_fe/releases/tag/v1.11.1) | 2026-11-24 | Web sign-in stale cookie cleanup race & verification retry fixes, Windows portable package launch |
| [**v1.11.0**](https://github.com/boitar/eros_fe/releases/tag/v1.11.0) | 2026-11-24 | Cross-platform login, Cloudflare loop, 30-day session center, sidebar & settings redesign, 4-mode app icons, desktop floating islands |
| [**v1.10.1**](https://github.com/boitar/eros_fe/releases/tag/v1.10.1) | 2026-11-11 | "Show Full Title" mode displaying event/circle prefix, main title, and subtitle on separate lines |
| **v1.10.0-nightly** | 2026-11-10 | First cross-platform launch of the redesigned UI & Liquid Glass system on Android and desktop (macOS / Windows) |
| **v1.9.2+566 (custom)** | 2026-10-16 – 11-03 | Integrated 11 foundational fix modules from upstream `master`, built iOS 27.1 native shell, iPhone Duo adaptive layout & UI P1–P5 redesign |

### 2027-01-02: v1.14.0, Annual Reading Report

Tag: `v1.14.0` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.14.0)).

- **Instant offline aggregation & incremental cross-device cloud favorite sync ([#54](https://github.com/boitar/eros_fe/pull/54)):** Opens immediately by aggregating local history, reading progress, downloads, and local favorites offline; optionally runs incremental cloud sync across all 10 favorite categories and notes to fuse cross-device reading footprints from prior devices.
- **Darkroom editorial themes, uncropped gallery covers & 3-level privacy:** Ships with four editorial paper themes (Darkroom Crimson Foil, Midnight Indigo, Washi Editorial, Gallery White) and three privacy levels (Explicit, Soft Blur, Safe Mode); frames covers with full uncropped double-layer gallery presentation alongside a 3D fanned book deck, 3D perspective crimson-gold foil summary card, and three 3D page-turn transitions (Stack, Flip, Curtain).
- **24-hour late-night dial, Top 5 core triggers offline commentary & physics pinball sync arena:** Charts daily reading rhythm and late-night peaks on a precision 24-hour dial with a dual-tone monthly firepower curve (backed by 30-minute local session merging that filters out lock-screen inflation); filters generic noise tags to surface Top 5 core triggers, Top 3 guilty-pleasure reads, and personalized annual titles/commentary from a local offline tag dictionary; turns incoming synced gallery covers into live pinballs in a built-in dual-flipper physics pinball arena while syncing.
- **Dec 20 – Jan 31 seasonal window, multi-form-factor layout & 3-mode high-res PNG export:** Automatically presents the seasonal entry from **December 20 through January 31** and locks onto the closing year across New Year's Day; adapts across phones, iPhone Duo postures (cover display, unfolded, book-folded, tabletop), tablets, and desktops, with one-tap high-resolution PNG export in Compact Card, Full Vertical Long Image, and Landscape Dual-Column Panorama layouts preserving theme and privacy settings.

### 2026-12-29: v1.13.3, Android image translation first-inference crash fix, macOS `Eros-FE` app naming & full-screen reader fix

Tag: `v1.13.3` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.13.3)).

- **Android image translation first-inference crash fix (Fixes [#59](https://github.com/boitar/eros_fe/issues/59), [#60](https://github.com/boitar/eros_fe/pull/60)):** Resolves release Android builds crashing immediately upon tapping the translate action in the reader for the first time by adding the required ONNX Runtime keep rules during build optimization, and adds automated package checks to the release build and signing pipelines to prevent future regressions.
- **macOS app naming & full-screen reader fix (Fixes [#55](https://github.com/boitar/eros_fe/issues/55), [#56](https://github.com/boitar/eros_fe/pull/56)):** Unifies the macOS app bundle (`Eros-FE.app`), system display name, and menu bar items across all supported languages from legacy `fehviewer` / `APP_NAME` to `Eros-FE` while keeping the application identifier unchanged so local settings and data are preserved on upgrade; removes the windowed titlebar placeholder in native macOS full-screen reading to eliminate the white top strip obstructing top bar actions, cleanly restoring traffic lights and top bar layout on exit across both glass and solid themes with notch safe-area support.

### 2026-12-28: v1.13.2, search stability & full-screen back swipe, image translation toggle fix & Korean support, and separate one-step & rule favorites

Tag: `v1.13.2` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.13.2)).

- **Image translation toggle fix & Korean support (Fixes [#46](https://github.com/boitar/eros_fe/issues/46), [#48](https://github.com/boitar/eros_fe/pull/48)):** Turning off **Show Translate Button in Reader** now reliably hides the button and status overlay across all galleries regardless of source language, prevents background prewarming or auto-translation, and takes effect immediately in open readers; adds Korean (`한국어`) as a target language across settings, preview rendering, auto-translation detection, and supported providers (system offline translation, DeepL, Google, OpenAI-compatible services) with Korean-friendly horizontal default layout, word-boundary wrapping, and balanced mixed-script spacing.
- **Search stability & full-screen back swipe (Fixes [#45](https://github.com/boitar/eros_fe/issues/45), [#44](https://github.com/boitar/eros_fe/issues/44), [#49](https://github.com/boitar/eros_fe/pull/49)):** Fixes repeated searches unexpectedly clearing input text and leaving the on-screen keyboard stuck across gallery details, reader pages, and home screens; clearing returns to the initial search view and cancels in-flight queries, while scrolling, submitting, or navigating cleanly dismisses the keyboard. With **Slide Out Page** enabled, the initial search screen, tag suggestions, and search results all support full-screen right-swipe back (dismissing the keyboard on gesture start while staying safe during favorite multi-selection and split-view layouts).
- **Separate One-Step Favorite & Rule Favorite (Fixes [#47](https://github.com/boitar/eros_fe/issues/47), [#50](https://github.com/boitar/eros_fe/pull/50)):** Splits **One-Step Favorite** and **Rule Favorite** into independent options under **E·H Settings**. Using One-Step Favorite alone silently saves to the last used category without **New Rule** prompts while long-press opens the clean category picker; both can coexist with clear priority hints across all six UI languages, seamlessly restoring One-Step Favorite for previously auto-migrated users with no rules while leaving existing custom rules untouched.

### 2026-12-25: v1.13.1, full-screen back swipe expansion, faster reader slide-out & portrait overlay safe-area fix

Tag: `v1.13.1` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.13.1)).

- **Full-screen back swipe & faster reader slide-out (Fixes [#39](https://github.com/boitar/eros_fe/issues/39), [#40](https://github.com/boitar/eros_fe/pull/40)):** With **Read Settings › Slide Out Page** enabled, vertical reading supports interactive full-screen right-swipe back from anywhere on screen while unzoomed (preserving vertical scrolling, double-tap zoom, and single-tap toolbar toggling; automatically disabled while zoomed in, with instant two-finger cancellation). Full-screen right-swipe back is also added across the **Gallery Details** page and all 4 sub-pages (**All Thumbnails**, **All Comments**, **Gallery Info**, and **Version Lineage**) without affecting desktop mouse selection or trackpads. Vertical slide-out dismiss distance in horizontal single-page, double-page, and foldable layouts is shortened (capped at `96pt`) with same-direction fling dismissal and instant reverse-pull spring-back.
- **Portrait favorite sheet & centered overlay safe-area fix ([#41](https://github.com/boitar/eros_fe/pull/41)):** Fixes top-corner status bar or system capsule cutouts in portrait layouts (such as iPhone Duo) being miscalculated as full-height sidebars, restoring symmetric horizontal centering for **Add to Favorites**, rule sheets, tag details, creator info, and card context menus while keeping landscape Dynamic Island and foldable avoidance intact. Adds comfortable bottom clearance above floating bars at normal heights, avoids double spacing with the keyboard open, and compacts decorative insets in very short windows to prevent overflow.

### 2026-12-16: v1.13.0, reader AI manga image translation & Apple minimum OS bump

Tag: `v1.13.0` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.13.0)).

- **Reader AI manga image translation ([#38](https://github.com/boitar/eros_fe/pull/38)):** Adds a circular Liquid Glass translate button beside the reader scrubber, compact stage status capsule, and native long-press menu; runs on-device bubble detection and Japanese OCR with on-demand models, preserves screentones and bubble outlines during erasure, supports vertical/horizontal typesetting, per-bubble inspection/manual editing (preserved across re-layout and cache updates), reading-order double-page reveal, and smart prefetch.
- **Multiple providers & privacy controls:** Integrates offline Apple (iOS 18+ / macOS 15+) and Android ML Kit System Translation, Google Translate, free Bilibili `Index-Translate` (plain text only), and custom OpenAI-compatible / DeepL APIs (keep existing key when left blank, keyless localhost/LAN/Tailscale/`.local`, per-gallery cost confirmation, custom timeout & fallback), plus a live typesetting preview card and 6-language localizations.
- **Minimum OS bump & `v1.12` legacy archive:** Due to native CoreML acceleration on Apple platforms, `v1.13.0` raises minimum OS requirements to **iOS / iPadOS 16.0+** and **macOS 14.0+**; users on iOS 15.5/15.6 or macOS 12.1 can stay on the archived [`v1.12.2`](https://github.com/boitar/eros_fe/releases/tag/v1.12.2) release and [`archive/v1.12-legacy-ios15`](https://github.com/boitar/eros_fe/tree/archive/v1.12-legacy-ios15) branch.

### 2026-12-06: v1.12.2, in-app update install, thumbnail continuation & iOS status bar scroll-to-top fixes, 4-stage byline parsing & Duo bar safe areas

Tag: `v1.12.2` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.12.2)).

- **In-app update download & install ([#32](https://github.com/boitar/eros_fe/pull/32)):** Adds live download progress, retry on failure, and desktop install-on-exit to the update sheet, wired to verified architecture-matched APK installs on Android, Sparkle 2 on macOS, and Velopack on Windows x64 portable builds (iOS keeps opening the Release page).
- **All Thumbnails pull-up continuation fix (Fixes [#33](https://github.com/boitar/eros_fe/issues/33), [#35](https://github.com/boitar/eros_fe/pull/35)):** Keeps detail previews at 9 thumbnails and measures actual grid columns/stride on pull-up to land precisely on #10 without skipping unseen images (also fixing repeated pull-ups jumping to #16, 40+ thumbnails/page, and split-pane offsets), while tapping the header always starts at #1.
- **iOS status bar tap-to-scroll-to-top fix (Fixes [#34](https://github.com/boitar/eros_fe/issues/34), [#36](https://github.com/boitar/eros_fe/pull/36)):** Restores status bar scroll-to-top on Gallery, Favorites, Search, All Thumbnails, Top List, and Log View; isolates Download Gallery/Archiver controllers; sets `scrollsToTop = false` on the native iOS horizontal category rail. Reading page is intentionally excluded to prevent accidental progress loss.
- **iPhone Duo group bar & 4-stage byline parsing ([#31](https://github.com/boitar/eros_fe/pull/31), [#30](https://github.com/boitar/eros_fe/pull/30), [#29](https://github.com/boitar/eros_fe/pull/29)):** Prevents the native vertical system bar on folded/unfolded iPhone Duo from occluding the group editor Done button and aligns the 24pt dual-pane top inset; adds 4-stage creator byline parsing, Liquid Glass long-press menu, and zero-result local keyword fallback.

### 2026-12-01: v1.12.0, Direct Connection, account assets & quota, favorite rules & batch management, gallery lineage/stats, dual-channel updates, download stall & search flicker fixes

Tag: `v1.12.0` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.12.0)).

- **Direct Connection & credential isolation ([#13](https://github.com/boitar/eros_fe/pull/13), [#24](https://github.com/boitar/eros_fe/pull/24)):** Replaces legacy domain-fronting while preserving full TLS verification, adding Standard (default, zero intrusion for proxies/VPN), Enhanced (TLS fragmentation), and Compatibility (TCP segmentation) modes with DoH sync/speed test, conflict detection, and 4-node diagnostics; isolates GitHub update API calls from site cookies and hardens redirect/cache boundaries.
- **Account assets, image quota & daily rewards ([#22](https://github.com/boitar/eros_fe/pull/22), [#21](https://github.com/boitar/eros_fe/pull/21)):** Adds on-demand GP, Credits, Hath, and Moderation Power display on the Account screen with live sync to the redesigned 3-state image quota sheet (account limits, IP unrestricted, IP HD-restricted); overhauls the dark scrollable reader 509 reload view and MPV 509 propagation; adds automatic *Dawn of a New Day* daily login reward claiming, a Settings home check-in badge, and a unified top banner queue.
- **Favorite rules, batch management, notes & scoped search ([#16](https://github.com/boitar/eros_fe/pull/16), [#15](https://github.com/boitar/eros_fe/pull/15)):** Adds tag and 10-category auto-routing favorite rules, a floating spring-animated card context menu with native haptics, a 2-column folder picker, and detail-page category popovers; adds multi-select batch move (with undo) and removal, inline favorite notes (200-char editor), scoped favorite search (`All / Title / Tag / Note`) with highlights, and iPhone Duo dual-pane polish.
- **Gallery info, on-demand stats & version lineage redesign ([#14](https://github.com/boitar/eros_fe/pull/14), [#19](https://github.com/boitar/eros_fe/pull/19)):** Rebuilds the gallery metadata page with luminous cards and a collapsed-by-default on-demand **Gallery Statistics** module (`stats.php` rankings & interactive visit charts); upgrades version lineage into a unified sheet with distinguishing title suffixes and download badge dots, fixes filtered long-press deletion on Downloads, and improves vertical/horizontal foldable-crease avoidance.
- **Download stability, dual-channel updates & cross-platform polish ([#23](https://github.com/boitar/eros_fe/pull/23), [#24](https://github.com/boitar/eros_fe/pull/24), [#25](https://github.com/boitar/eros_fe/pull/25), [#20](https://github.com/boitar/eros_fe/pull/20), [#27](https://github.com/boitar/eros_fe/pull/27), [#28](https://github.com/boitar/eros_fe/pull/28)):** Fixes the 1000× Dio timeout bug behind 0 B/s stalls and refactors H@H node switching, per-image error isolation, and 3 auto-fill rounds; adds a redesigned About card and Stable/Nightly SemVer update checks; adds manual forum avatar reload (with Cloudflare retry) and flicker-free pinned avatar caching; fixes iOS native search-bar keyboard/typing/IME flicker, scopes favorite-search and clear-button rebuilds, and syncs debounced "Add to quick search" menu state ([#28](https://github.com/boitar/eros_fe/pull/28)); fixes iOS home top-banner abnormal blur masking, native navigation-bar clipping, and glass outer shadows ([#27](https://github.com/boitar/eros_fe/pull/27)); improves Flutter glass popup legibility on Android, macOS, and Windows with opaque accessibility fallbacks; enables tag-driven CI version injection across all 4 platforms ([#17](https://github.com/boitar/eros_fe/pull/17), [#18](https://github.com/boitar/eros_fe/pull/18)).

### 2026-11-26: v1.11.2, login layout fix, iOS background downloads & incremental updates

Tag: `v1.11.2` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.11.2)).

- Fix the blank sign-in screen on Android, iOS, and narrow desktop windows caused by loose `CupertinoPageScaffold` constraints collapsing the mobile login curtain `Stack` (Fixes [#9](https://github.com/boitar/eros_fe/issues/9), [#10](https://github.com/boitar/eros_fe/pull/10)).
- Add iOS background gallery download keep-alive with iOS 26+ `BGContinuedProcessingTask` live progress, non-interrupting audio keep-alive fallback, and silent completion notifications ([#8](https://github.com/boitar/eros_fe/pull/8)).
- Add gallery version lineage (`Parent` / `Newer Versions` navigation) and crash-safe incremental updates for downloaded galleries that reuse existing local images and keep reading progress.

### 2026-11-24: v1.11.1, web sign-in reliability

Tag: `v1.11.1` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.11.1)).

- Wait for stale sign-in cookies to be cleared before loading the sign-in page. If cleanup fails, show a retry instead of opening the page with stale state.
- Let users retry when opening a verification window fails, and release the busy state when retrying Ex access ends.
- Distinguish web sign-in from security verification, and fix WebView layout and controls across platforms ([#7](https://github.com/boitar/eros_fe/pull/7)).

### 2026-11-24: v1.11.0, cross-platform login, sidebar and settings redesign

Tag: `v1.11.0` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.11.0)).

- **Sidebar, settings and multi-appearance app icons ([#6](https://github.com/boitar/eros_fe/pull/6)):**
  Unified cross-platform sidebar and settings navigation with a new SVG icon set. Added 4-mode app
  icon switching (**Auto / Light / Dark / Classic Purple**) across iOS alternate icons, macOS dynamic
  Dock icon, Android `<activity-alias>` launchers and Windows multi-size `.ico` synced with system
  theme, reflected in the login brand badge. Fixed iOS split-settings selection and detail stack sync,
  and unified desktop settings split initial/reset width to 34%.
- **Redesigned login, Cloudflare verification loop and 30-day session center ([#6](https://github.com/boitar/eros_fe/pull/6)):**
  New cover-curtain mobile login and two-column desktop login with smart clipboard cookie parsing,
  `/cdn-cgi/trace` egress check and Asia-node notice. Network layer detects `cf-mitigated: challenge`
  and resets failed `.exhentai.org` handshakes; the reworked in-app verification browser auto-submits
  login and fetches `igneous`. Tapping the logged-in avatar opens the account & 30-day session page
  with unified re-authentication and an in-app expiry top banner.
- **Desktop three-pane floating islands and group management:** Upgraded macOS/Windows to floating
  island panes and redesigned desktop group management/editing. Fixed Windows Settings middle-pane
  crash (`PackageInfo`), Dart-only proxy plugin registration and Skia fallback; fixed macOS reader
  top bar overlap with traffic-light controls and file-picker entitlements.
- **Secondary pages and sheets redesign:** Unified search, add tags, rating, archiver, torrents,
  filter, image search, page jump / seek (with first/prev/next/last buttons), favorite order and
  search "More" into the new sheet and button hierarchy (native UIKit sheets on iOS with Liquid Glass).
- **iOS native shell, iPhone Duo and Android glass polish:** Fixed iPhone Duo vertical sidebar
  overflow locking out Settings when History is enabled ([#5](https://github.com/boitar/eros_fe/pull/5)).
  Extended open Duo gallery detail backdrops under the trailing system bar, moved Duo search actions
  to the system bar, and fixed pane bar ownership and detail entry right-edge flicker. Added scroll
  edges to single-bar pages, cached native glass views to eliminate modal overlay bleed/redraw,
  improved Android glass top bar & `GlassBackdropGroup` sharing, restored long-press favorite card
  haptics and fixed LiveContainer pagination NaN crashes.
- **Issue responses:**
  - Fixed [#2](https://github.com/boitar/eros_fe/issues/2) ([#4](https://github.com/boitar/eros_fe/pull/4)):
    tapping the artist/group byline below a gallery title no longer double-quotes the query
    (`artist:""name"$"`), matching tag-list searches.
  - Follow-up on [#1](https://github.com/boitar/eros_fe/issues/1#issuecomment-6833126811): the
    suggestions for full-screen swipe-back on gallery detail and double-tap exit in the reader have
    been noted for evaluation in a future release.

### 2026-11-11: v1.10.1, show full title

Tag: `v1.10.1` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.10.1)).

- **Show Full Title** (Settings › Appearance and Layout, below the Japanese title switch, off by
  default). Many gallery titles look like `(Event) [Circle (Artist)] Romanized Title | Original Title
  [Language]`, and the romanized part alone is often hard to read. With the switch on:
  - gallery cards (list, small list, grid, waterfall) put the event/circle prefix on its own dimmed
    line, then the main title, then the title after `|` on its own line;
  - the gallery page title shows the full title in two parts instead of only the English part.
  With the switch off, everything looks as before.

### 2026-11-10: v1.10.0-nightly, UI redesign for Android and desktop

Tag: `v1.10.0-nightly` ([release](https://github.com/boitar/eros_fe/releases/tag/v1.10.0-nightly)).

- **The whole UI was reworked to support Android and desktop.** Liquid Glass components now run on
  Android, macOS and Windows; macOS 26+ uses native AppKit glass. See *Cross-platform native interactions & adaptive layouts* above.
- **Desktop:** sidebar navigation, card hover and right-click actions, keyboard shortcuts, two-pane
  settings and a desktop reader.
- **Android:** glass home with a search capsule, large-screen navigation rail, solid Material 3
  variant, glass reader and redesigned settings.
- **Top bar blur** ([#1](https://github.com/boitar/eros_fe/issues/1)): at rest, the first list item
  is no longer covered by the Liquid Glass blur; the soft edge appears only once content scrolls under
  the bar, on iOS, iPadOS and Android. The macOS title bar no longer shows a separate white strip.
- **Packages:** iOS (unsigned IPA), Android (arm64-v8a, armeabi-v7a, x86_64 and universal APKs) and
  macOS (DMG). Windows will follow.

<details>
<summary>Early custom foundation & prototype iterations (2026-10 – 2026-11-03)</summary>

### 2026-11-03: hidden tab entry and language section fixes (builds 94–95)

Tags: `2026-11-02-hidden-tab-entry`, `2026-11-02-language-section-fix`,
`2026-11-03-custom-hidden-tab-language`.

- **Hidden tab entry on the older glass top bar** (reported upstream in
  [erosTeam/eros_fe#24](https://github.com/erosTeam/eros_fe/issues/24#issuecomment-6528333971)).
  Below iOS 27.1 with Liquid Glass on, the entry at the left of the gallery, favorites, toplist and
  download top bars always opened History, whichever tab was hidden in Tab Bar Settings.
  - One hidden tab now shows that tab's icon and opens it directly.
  - Several hidden tabs show ⋯, which opens a picker in the order set in Settings.
  - No hidden tabs means no entry; pages opened from the entry show Back; safe mode shows no entry.
  - The data is shared with the iOS 27.1 native shell.
- **Language section colors.** In dark mode, Settings › Advanced showed a pure-black, square block
  around "Language", and its card was narrower, greyer and less rounded than the other groups. That
  group still used Flutter's own `CupertinoListSection.insetGrouped`; it now uses the shared
  `SliverCupertinoListSection.listInsetGrouped`, and a test keeps Flutter's section out of `lib/`.
- Verification: 870 Flutter tests pass, and the new tests fail when the fix is reverted. On the
  newest installed runtime, iOS 27.1 (24A94425), the iPhone Duo simulator shows the language card
  matching the other groups with a working language menu; the glass top-bar entry passed its full
  matrix on the iPhone 18 Pro Max / iOS 27.0 simulator. The unsigned IPA (build 95) is on this fork's
  [Releases](https://github.com/boitar/eros_fe/releases/latest). Physical-device behavior is still
  unconfirmed.

### 2026-11-01: Cloudflare verification and UI polish (builds 79–93)

Tags: `2026-11-01-cf-verification`, `2026-11-01-custom-ui-refresh`.

- **Cloudflare verification.** The forum (forums.e-hentai.org) is behind Cloudflare. Switching sites
  used to request the forum as a side effect; when blocked, the whole "Just a moment..." HTML page was
  shown as an error.
  - Switching sites now only sets the site, fetches igneous and selects the profile; it no longer
    requests the forum.
  - A blocked forum request is recognized as a Cloudflare block. The app asks whether to verify in
    the built-in browser and retries once after verification.
  - Settings › Site has a new "Cloudflare verification" entry.
  - Network errors report only the body length instead of the full HTML.
  - The built-in verification page no longer stays blank, which also restores verification during
    avatar upload.
- **Large waterfall tags.** Cards show 3 rows of tags (4 on narrow cards) instead of 2. Watched
  tags come first and are never folded into "+N".
- **Haptics.**
  - Tab switches use a crisp glass-like tap.
  - Native bar buttons, vertical bar buttons, opening menus and Back give a light tap.
  - Selection ticks use the app's own native channel.
- **Card size.** "Custom width" became five steps per list style, with the column count computed
  from the actual column width.
- **Native shell polish.**
  - Tapping the current tab again first pops to the root page.
  - In single-column layouts, the primary column stays visible during the detail transition.
  - The detail background uses the same image as the cover, so switching galleries no longer
    flickers.
  - The native bar keeps the page title while a dialog is open.
  - Every pushed page provides its top-bar configuration to the native shell, guarded by a source
    test.
- **Graphite grain.** Fixed the grid seams in the background grain.
- **Verification.**
  - All 841 Flutter tests passed; `flutter analyze lib test` reported 0 errors.
  - On the highest installed runtime, iOS 27.1 (24A94425), the iPhone Duo Simulator confirmed that
    switching sites shows no popup, and that the Cloudflare page loads and reports success.
  - Unsigned IPA build 93 is published on this fork's [Releases](https://github.com/boitar/eros_fe/releases/tag/2026-11-01-custom-readme-refresh).
  - Behavior on a physical device is still pending.

### 2026-10-30: fix black screen on device launch

Tag: `2026-10-29-ui-refresh-blackscreen-fix`.

- The canvas color is applied only to the app's own windows (with a root view controller at normal
  window level). System text and keyboard windows stay transparent, which fixes a fully black screen
  after launch on device.

### 2026-10-29: UI redesign (P1–P5)

Tags: `2026-10-29-ui-refresh-p1-palette` through `2026-10-29-ui-refresh-p5-unification`.

- **P1 palette.** Semantic color tokens (canvas, surface, field, hairline, text1–3 and more) cover
  light, dark, increased contrast and elevated: eight variants in total.
  - Restores the dark mode effect setting (Graphite / Pure Black).
  - The native side syncs window and tab-bar host colors.
- **P2 large waterfall.** Rewrites the card look, cover ratio and decoding, the info area and the
  two-row tags.
  - The column count adapts to the list's actual width.
  - On an open iPhone Duo the list spans the fold.
- **P3 gallery detail.** Rebuilds the first screen: ambience, equal-area cover, title parsing and
  a title sheet.
  - Adds a native "Share + …" menu and redesigns tags, comments and thumbnails.
  - Two columns at ≥ 700pt width or on an open iPhone Duo.
- **P4 settings.** Grouped home page, profile row, native pull-down menus, one grouped list style
  and a shared sub-page shell.
- **P5 unification.**
  - Switches follow the accent color.
  - Adds a glass fallback bar for iOS 26–27.0.
  - Inline notes move to section footers.
  - Adds immersive large cards and canvas grain.

### 2026-10-28: iPhone Duo adaptation and reader update

Tags: `2026-10-28-iphone-duo-adaptive`, `2026-10-28-custom-iphone-duo`.

- Bridges iOS 27.1 reserved regions and hinge geometry, chooses the adaptive layout from available
  space, and keeps a fallback for older systems.
- Each tab keeps its own navigation, gallery and search state. Updates the native top bar, segmented
  category bar, scroll fade and localized strings.
- The reader improves single/double pages, continuous reading, thumbnails, system bars and safe
  areas, and fixes controller lifecycle and image request locks on re-entry.

### 2026-10-26: favorite form compatibility and confirmed saves

Tags: `2026-10-26-favorite-form-fix`, `2026-10-26-custom-favorite-form-fix`.

- Favorites submit URL-encoded forms, avoiding the HTTP 403 triggered by multipart text forms.
  Archive downloads, My Tags, site settings and comments got the same fix.
- A save must be confirmed by reading back the category and note; a removal must confirm the
  gallery is no longer favorited. Each operation sends one POST, with bounded readbacks when the
  outcome is uncertain.
- All 554 Flutter tests passed. Twelve native cases passed on iPhone 18 Pro, iPad Pro 11-inch (M5)
  and iPhone Duo.

### 2026-10-18: save gallery images to Photos

Tags: `2026-10-18-gallery-save-cache`, `2026-10-18-custom-gallery-save-cache`.

- Menus offer "Save current image" and "Save original image". The current image reuses the cache
  first. The original reuses only a file confirmed to be the original.
- iOS imports through PhotoKit with add-only access and keeps format, transparency and animation.
  Permission, download, format and write errors stay distinct.
- All 511 tests passed. PNG, JPEG and GIF files in Photos match their source SHA-256 hashes.

### 2026-10-16: eleven modules integrated into custom

`custom` starts at fixed master `2fe86b737` and merges eleven independently deliverable modules in
order. Each module branch holds one complete commit directly on master:

| Module | Use | Independent branch |
| --- | --- | --- |
| Waterfall stability | Settings › Layout › Waterfall / Waterfall - Large | `codex/custom-waterfall` |
| Downloads | Recheck existing files after pause, continue or folder restore | `codex/custom-downloads` |
| Favorites | Traditional/glass forms, server confirmation, account isolation | `codex/custom-favorites-verified` |
| Sharing | Native iOS/iPadOS links, images, files and exports | `codex/custom-sharing` |
| History | Shared initialization, serialized writes, awaited sync | `codex/custom-history` |
| Visible group index | Stable visible UUID/page mapping and restart restoration | `codex/custom-group-index` |
| Action accessibility | Labels for traditional controls | `codex/custom-accessibility` |
| Haptics | Native bridge, progressive pulls and operation feedback | `codex/custom-haptics` |
| Avatar | Album/Files/URL, verified retry and local preview | `codex/custom-avatar` |
| Grid tags | Aligned cards and two-row horizontal tags | `codex/custom-grid-tags` |
| Liquid Glass | Settings › Style: native navigation, top bars, popups and safe areas | `codex/custom-liquid-glass-verified` |

The integration passed all 486 tests. iPhone 18 Pro and iPad Pro 11-inch (M5) passed 42 native
cases. The current grid tags tag is `2026-10-15-custom-grid-tags-independent-verifier`.

</details>

## Build and verify

Use Flutter 3.47.1 (minimum 3.47.0) and Xcode 27. In a new checkout, prepare the local
configuration, then run:

```sh
cp lib/config/config.dart.sample lib/config/config.dart
analysis_before="$(mktemp)"
cp analysis_options.yaml "$analysis_before"
flutter pub get --enforce-lockfile
cp "$analysis_before" analysis_options.yaml
dart analyze --format=machine
flutter test --no-pub
```

Simulator builds use the `Debug-SimulatorUI` configuration, which omits MLKit and the legacy archive
downloader registration. Native verifiers live in `benchmark/*_ui_tests/run-native.sh`. They take
the device UUID, an output directory outside the checkout and a unique run name, for example:

```sh
bash benchmark/favorites_ui_tests/run-native.sh \
  "$DEVICE_UUID" "$OUTPUT_DIRECTORY" favorites
```

For glass combinations, prefix the favorites, avatar, group-index, haptics or downloads runner with
`EROS_VERIFY_GLASS=1`.

**Not yet verified:**
- Physical-device VoiceOver and vibration strength
- OCR and legacy archive downloads
- LiveContainer
- Real-network Cloudflare blocks and forum uploads

Simulator results do not substitute for these checks.

## Installation

Cross-platform packages for this fork are published on [GitHub Releases](https://github.com/boitar/eros_fe/releases) across two channels—**Stable** ([Latest](https://github.com/boitar/eros_fe/releases/latest)) and **Nightly**—complete with `SHA256SUMS.txt` checksums:

- **Android:** Signed APKs (`arm64-v8a` for most modern phones, or `universal` if unsure about your device's ABI).
- **iOS / iPadOS:** Unsigned arm64 IPA (`Eros-FE_<version>-unsigned.ipa`, Bundle ID `cn.honjow.fehv`, iOS 16.0+ starting in `v1.13.0`; for iOS 15.5/15.6 use [`v1.12.2`](https://github.com/boitar/eros_fe/releases/tag/v1.12.2)). Sign and install using [AltStore](https://altstore.io) / SideStore or similar tools; back up app data before replacing an existing installation with the same Bundle ID.
- **macOS:** Universal DMG (Apple Silicon + Intel, ad-hoc signed, macOS 14.0+ starting in `v1.13.0`; for macOS 12.1 use [`v1.12.2`](https://github.com/boitar/eros_fe/releases/tag/v1.12.2)). Open and drag Eros-FE to Applications; the first launch may require right-click › Open.
- **Windows:** Portable x64 ZIP package—extract and run `fehviewer.exe` directly.

> In-app **Settings › About** supports checking both Stable and Nightly update channels. Upstream builds are on [erosTeam/eros_fe Releases](https://github.com/erosTeam/eros_fe/releases/latest) (without this fork's enhancements).

## Features

- [x] Native cross-platform support for iOS, iPadOS, Android, macOS, and Windows with adaptive tablet, desktop, and foldable layouts
- [x] Light / Graphite / Pure Black themes, Liquid Glass / Frosted Glass / Solid material switching, and 4-mode multi-appearance app icons
- [x] Popular, Watched, Home, Favorites, and custom groups combining multiple conditions with independent styles
- [x] List, waterfall, and grid views with 5-step width-adaptive card sizes
- [x] Gallery information & on-demand statistics, unified version lineage, image viewer, and automatic page turning
- [x] Built-in Direct Connection (SNI bypass & DoH), E-Hentai / ExHentai switch, and end-to-end Cloudflare verification
- [x] Search, advanced search, image search, tag translation, and tag suggestions while searching
- [x] Sign-in, 30-day session management, full account assets (GP / Credits / Hath / Moderation Power), 3-state image quota, and automatic daily login reward claiming
- [x] Biometric lock and in-app Stable / Nightly dual-channel update checks
- [x] Auto-routing Favorite Rules, floating card context menus, batch move/removal, inline favorite notes, and scoped favorite search
- [x] Post, vote on, and translate comments; forum avatar management (manual forced reload & flicker-free cache) and quick replies
- [x] EH settings and My Tags sync; long-press a tag for quick settings
- [x] Downloads, original images, archive downloads, incremental updates for downloaded galleries, and iOS background download keep-alive
- [x] WebDAV sync for history, quick search, reading progress, and group configuration
- [x] Hide images with QR codes and similar ad images by pHash

## Translations

Pull requests are welcome. App strings are in `lib/l10n/{lang}.arb`.

## Thanks

The UI mainly follows [E-HentaiViewer](https://github.com/kayanouriko/E-HentaiViewer). Code and logic
from these projects were used and referenced:

- [E-HentaiViewer](https://github.com/kayanouriko/E-HentaiViewer)
- [EhViewer](https://github.com/seven332/EhViewer)
- [EhTagTranslation/Database](https://github.com/EhTagTranslation/Database) (tag translations)

Translation contributors:

- [KeepSOBP](https://github.com/KeepSOBP): Korean
- [pursel](https://github.com/pursel), [Gigas002](https://github.com/Gigas002): Russian
- [cristal-node](https://github.com/cristal-node): Japanese

## Dependencies (partial)

- Network: [dio](https://pub.dev/packages/dio)
- State management: [getx](https://pub.dev/packages/get)
- Database: [sqflite](https://pub.dev/packages/sqflite)
- Persistence: [shared_preferences](https://pub.dev/packages/shared_preferences)
- Internationalization: [intl](https://pub.dev/packages/intl)
- Images: [cached_network_image](https://pub.dev/packages/cached_network_image), [extended_image](https://pub.dev/packages/extended_image)
