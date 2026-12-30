# VeloDisk — Brand & Design System

> VeloDisk is an independent local storage health and performance lab for HarmonyOS. This document defines the own-brand redesign: identity, navigation, pages, components, reports and attribution. It deliberately does not reuse the DiskInfo/DiskInfo NVMe name, wordmark, icon or onboarding layout.

## Brand

- **Name:** VeloDisk
- **Developer contact:** damncabbage@163.com
- **Tagline:** Storage health and performance / 磁盘健康与性能实验室
- **Icon:** original VeloDisk mark — deep ink-indigo rounded square, cyan→violet speed-gauge arc with ticks, and a white/icy-cyan V at the centre. Real asset uploaded as Brand Asset key `velodisk-app-icon` (source: `entry/src/main/resources/base/media/startIcon.png`). Never replace with initials, emoji or the old DiskInfo drive icon.
- **Voice:** precise, calm, local-first, technical. No marketing hype; no “DiskInfo NVMe” wording in the app chrome.
- **Accent:** Velo Violet `#6D5BFF` (dark-mode companion `#948AFF`); icon uses violet `#8A6CFF` and cyan `#4AE2FF`.
- **Independence:** not affiliated with or endorsed by DiskInfo, CrystalDiskInfo or CrystalDiskMark. Attribution lives in the Credits page and notices.

## Information architecture

The shell is a **narrow icon rail** (88vp) with icon + short label, not the old 280vp DiskInfo-style sidebar with an inline drive list.

- **Overview / 概览** — brand hero; “My devices” cards (real scanned devices with health); three equal-height capability cards (SMART health, performance lab, local reports); a compact Studio / Aurora / Midnight style switcher; local-privacy note.
- **Devices / 设备** — disk selector chips when multiple disks exist; device header; health / temperature / life / power-on KPI cards; device information; temperature history; SMART table; HDD tip; export action. Disk selection lives here, not in the rail.
- **Performance / 性能** — device dropdown (internal app storage + mounted external volumes), benchmark profile/size/count selectors, note card, Start/Stop, progress, CDM-style horizontal result bars that update live; external-storage performance caveat; export after a terminal run.
- **Settings / 设置** — grouped settings; appearance with Studio/Aurora/Midnight preview cards, light/dark/auto, Velo accent plus other accents.
- **Diagnostics / 诊断** — environment/version rows and monospaced recent scan messages.
- **About / 关于** — VeloDisk brand card, version, developer `damncabbage`, contact email, application ID, and one prominent **Open source & thanks** entry.
- **Credits / 开源项目与致谢** — thank-you card plus project list: VeloDisk, DiskInfo (Huawei AppGallery app + open-source project, Li Chen), CrystalDiskInfo, CrystalDiskMark; expandable MIT texts and notices.

Desktop/tablet wide (≥840vp) uses the rail; compact shells use Overview/Devices bottom tabs with Performance/Settings/About icons in the title bar. Top title bar actions on the main shell: the single Read drive / Stop / End reading slot, Export when a device is selected, Diagnostics and Settings.

## Three styles (display names)

Internal keys remain `classic`, `crystal`, `nocturne` for migration, but the UI names are:

- **Studio** (classic): clean flat ice-white cards, violet accent, 16vp radius. Default.
- **Aurora** (crystal): bright glass with translucent surfaces, blur, ice-blue accents, 22vp radius. Dark variant uses deep-blue glass.
- **Midnight** (nocturne): dark instrument panel, 8vp radius, monochrome numerals, phosphor-green accent. Light variant is a daylight lab.

Existing layout shell is intentionally restyled: the icon rail replaces the wide sidebar; the Overview replaces the old “How to use” step block; the About page is own-brand and links to a dedicated Credits page.

## Layout & tone

- Rail 88vp, icon 44vp brand at top, nav items 58vp tall, 10fp labels, active tint + accent icon/text; warnings appear as a small caution dot on Devices; scanning shows a small spinner.
- Page padding 24/20/16; cards gap 14/12; card padding 18/16; KPI strip 4 cards (wrap 2×2).
- Max content width: Overview 1040vp (rail layout), Devices/Performance 960–1040vp.
- Typography: HarmonyOS Sans/system; 30 Bold hero brand, 26 page titles, 20–24 Bold KPI values, 15 Medium card titles, 12–14 body/labels, 10–11 captions; monospace for benchmark numbers, SMART IDs/raw and technical paths.
- Surfaces: Studio flat; Aurora glass + blur; Midnight solid, 1px borders. Keep light/dark resources for all three.
- Buttons: primary accent, secondary tint, ghost; heights 40–48; touch ≥44. Single reading action slot changes label/state; never duplicate read/end as two buttons. No hover-only affordances.

## Key components

- **Overview device card:** drive icon tile, model (ellipsis), bus · capacity, health dot + label, chevron; whole card click selects that device and opens Devices.
- **Capability card:** accent icon tile, title, short description; all cards in a row use the same fixed height (176vp) and allow up to three lines so a short first description no longer produces a shorter card; no fake metrics.
- **Style quick switcher:** three compact pills in the Overview, each with the style's own accent dot; selection applies immediately, persists through SettingsService, and stays in sync with the detailed preview in Settings → Appearance.
- **Benchmark bar row:** test label + random/sequential; per direction a label, numeric MB/s (monospace), magnitude bar relative to run peak, IOPS + latency below. No repeated column-header row in the app UI. External target warning above.
- **Report export sheet:** TXT/PNG cards, filename/format, options note, busy/status/error; system save picker.
- **Read warning dialog:** shown only after every external volume reports unmounted (state 0); fixed title and action row; the reason + three numbered points + system-note area scroll inside a window-height-aware body (max 420vp) so the 取消 / 确认读取 buttons are always visible on short windows.
- **Credits:** own-brand thank-you card; separate source cards; licenses collapsible. Always show the Huawei AppGallery DiskInfo thanks — 李晨 / `com.52wfun.diskinfo`.

## Copies that must stay honest

- SMART/Identify remains USB-only; internal storage target is the app storage region (benchmark), not SMART.
- Direct I/O warning when native O_DIRECT is unavailable.
- External benchmark caveat: enclosure bridge, USB/interface speed, filesystem and cache affect results; treat as relative.
- USB read confirmation appears only after the user has safely ejected every external volume. It must explain that the current HarmonyOS public API does not allow SMART reads while mounted, that VeloDisk will not force-unmount a mounted volume, and that taking over the USB interface after ejection does not interrupt a filesystem still in use. The system USB-removal notice is not evidence of active writing or data damage. Keep the system limitation framing, not an app bug or read failure.
- Credits state independence/non-affiliation.

## Reports

Paper-white report independent of app style; VeloDisk icon in header; accent follows style (Studio Velo/selected accent, Aurora `#0A84FF`, Midnight `#087F5B`); files named `VeloDisk-Health-*` / `VeloDisk-Benchmark-*`; footer says generated locally by VeloDisk; credits are in the app, not in every report.

## Brand/attribution baseline

- Huawei AppGallery DiskInfo: 李晨 (Li Chen), `com.52wfun.diskinfo`; thank explicitly.
- Upstream DiskInfo repository: https://github.com/IChuJianI/DiskInfo — MIT, Copyright (c) 2026 李晨.
- CrystalDiskInfo: hiyohiyo, MIT, Copyright (c) 2008–2023.
- CrystalDiskMark: hiyohiyo, MIT, Copyright (c) 2007–2026.
- VeloDisk modifications/branding: Copyright (c) 2026 damncabbage.

## Do / Don't

**Do** use the new gauge+V icon; use VeloDisk everywhere except attribution; keep all health/benchmark/export functions; keep device dropdown and live results; show external/caching/cleanup warnings only for the current target/run; include developer email.

**Don't** call the app DiskInfo NVMe, use the old blue drive icon, reuse the old “How to use” steps/sidebar drive list, claim affiliation with Huawei/CrystalDisk, or hide open-source attribution. No stock photos, neon excess, or invented metrics.
