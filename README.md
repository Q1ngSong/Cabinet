<p align="center">
  <img src="public/assets/images/banner.png" width="100%" alt="Cabinet" />
</p>

<h1 align="center">Cabinet</h1>

<p align="center">A little room for your menu bar.</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-15803d?style=flat&amp;labelColor=1c2030" alt="License: MIT" height="26"></a>
  <a href="#build-locally"><img src="https://img.shields.io/badge/macOS-27-2c3246?style=flat&amp;labelColor=1c2030" alt="macOS 27" height="26"></a>
  <a href="https://q1ngsong.github.io/Cabinet/"><img src="https://img.shields.io/badge/Website-1c2030?style=flat" alt="Website" height="26"></a>
  <a href="https://github.com/Q1ngSong/Cabinet/releases" title="Total downloads of all release assets across all versions"><img src="https://img.shields.io/github/downloads/Q1ngSong/Cabinet/total?style=flat&amp;label=Downloads&amp;color=4c8dff&amp;labelColor=1c2030" alt="Release asset downloads" height="26"></a>
  <a href="https://github.com/Q1ngSong/Cabinet/releases"><img src="https://img.shields.io/badge/All%20releases-1c2030?style=flat" alt="All releases" height="26"></a>
  <a href="#use"><img src="https://img.shields.io/badge/Quick%20start-1c2030?style=flat" alt="Quick start" height="26"></a>
  <a href="#support"><img src="https://img.shields.io/badge/Support-1c2030?style=flat" alt="Support Cabinet" height="26"></a>
  <a href="README.md" title="English README"><img src="https://img.shields.io/badge/English-7c3aed?style=flat" alt="English" height="26"></a>
  <a href="docs/README.zh-CN.md" title="简体中文 README"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-7c3aed?style=flat" alt="简体中文" height="26"></a>
</p>

A small menu bar utility for macOS 27. Organize your icons into rows and switch to the ones you need.

> 🎉 **[Cabinet 1.1.0](https://github.com/Q1ngSong/Cabinet/releases/tag/v1.1.0)**
> A hands-on keyboard tutorial, more reliable icon discovery, and an optional Notification Center workaround in Beta Testing.

## Demo

Select a row to show only that row's icons, together with the icons you've set to remain visible.

[![Cabinet menu bar grouping: the Work row is selected, pinned icons remain visible, and mouse controls and keyboard shortcuts are shown](public/assets/images/cabinet-demo-en.png)](https://q1ngsong.github.io/Cabinet/#demo)

[Watch the menu bar demo](https://q1ngsong.github.io/Cabinet/#demo)

## Download

[GitHub Releases](https://github.com/Q1ngSong/Cabinet/releases) · macOS 27 · Apple Silicon

### First installation

Cabinet is an independently maintained open-source project. We cannot currently afford the Apple Developer Program's annual fee, so Cabinet does not have an Apple-issued Developer ID signature and has not been notarized by Apple.

1. Download Cabinet from the official GitHub Releases above, open the DMG, drag Cabinet into **Applications**, and try opening it once.
2. If macOS says the developer cannot be verified or Apple cannot check the app for malicious software, open **System Settings → Privacy & Security → Open Anyway**, then follow the prompts to confirm opening Cabinet. See [Apple's instructions](https://support.apple.com/en-us/102445).
3. Once Cabinet opens, follow the first-use tutorial or use **Diagnostics** to grant Accessibility access for menu bar management. This is separate from the first-launch approval.

Cabinet is [MIT-licensed](LICENSE). Its source code is open for anyone to review and audit, with build instructions available for those who prefer to build it themselves. We firmly reject malicious code in any form.

## Use

- Start with the guided tutorial: grant Accessibility access, open the tray with ⌥M, switch rows directly with ⌥← / ⌥→, and jump to a row with ⌥ + a number. It follows your current shortcuts and can be replayed from Settings or Getting started.
- Assign menu bar items to rows. Items outside every row keep their normal visibility.
- Left-click the single menu bar icon for the next row; right-click to open the tray.
- Choose from 20 solid menu bar icons. Offset is the default, with a colored mark in Settings and Help.
- Use Diagnostics to grant Accessibility access, check menu bar readiness and copy a diagnostic report.
- Double-click a row name to rename it. Drag between rows to move an icon, or within a row to reorder it, then apply the changes together.
- Customize global shortcuts for the tray, Settings, next row and previous row.
- In the native tray, use Tab / ↓ for the next row, Shift-Tab / ↑ for the previous row, 1–9 to select, and Esc to close.
- Choose light or dark Liquid Glass. Open the app icon in Settings for Thanks, Getting started, Changelog and Support.
- Use **Show all icons** to pause hiding. A normal quit restores visibility; input-menu recovery also runs on the next launch after an interrupted shutdown.

## TODO

- [ ] **[#1](https://github.com/Q1ngSong/Cabinet/issues/1): open Notification Center by clicking the menu bar date and time — partially addressed in 1.1.0.**

You can enable **Notification Center link (Beta)** on the **Beta Testing** page in Cabinet's settings window. The workaround briefly reveals menu bar icons while handling the date click, then restores the selected row. This is a trade-off we made to preserve row filtering. It is still not fully reliable, so it remains an optional Beta feature, off by default. If you rely on the date-and-time entry point, we hope this patch helps.

Our preferred alternative is macOS's own **Notification Center Hot Corner**, set to the top-right corner near the date and time. In **System Settings → Desktop & Dock → Hot Corners**, assign that corner to Notification Center; moving the pointer into it opens the panel. See [Apple's Hot Corners guide](https://support.apple.com/en-euro/guide/mac-help/mchlp3000/27/mac/27).

## Build locally

Requires macOS 27 and an Xcode or Command Line Tools installation containing the macOS 27 SDK. This snapshot is built with Swift 6.4. Swift Package Manager downloads Sparkle for in-app updates.

Cabinet uses private macOS menu-bar interfaces, so future system updates may require compatibility changes.

```sh
sh scripts/build.sh
```

The application is written to `dist/Cabinet.app`. Source checkouts use ad-hoc signing and do not require the maintainer’s certificate. Grant Accessibility access through Diagnostics; Screen Recording access is not required. Ad-hoc rebuilds can require Accessibility reauthorization, so keep a consistent signing identity for an installed build.

To use your own certificate, set `CABINET_SIGNING_IDENTITY` when building. An optional, ignored `Configuration/signing.json` can pin a local certificate; when present, the build checks that identity and never silently falls back. The maintainer’s local signing configuration is not distributed.

## Key API references

[Menu-bar feature and API reference](docs/MENUBAR_APIS.md) — core discovery, permission, visibility and recovery APIs, followed by the interfaces behind row switching, tray controls, and shortcuts.

## Support

Report bugs and suggest improvements through [GitHub Issues](https://github.com/Q1ngSong/Cabinet/issues). To support development, click the app icon in the top-left corner of Settings and open **Support**.

## License and attribution

Cabinet is licensed under the [MIT License](LICENSE). Copyright (c) 2026 Yuyang Zhang.

The help window includes Marked under its MIT license. See [third-party notices](THIRD_PARTY_NOTICES.md).
