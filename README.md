<p align="center">
  <img src="public/assets/images/banner.svg" width="100%" alt="Cabinet — v1.0.3" />
</p>

<h1 align="center">Cabinet</h1>

<p align="center">A little room for your menu bar.</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Noncommercial-2c3246?style=flat&amp;labelColor=1c2030" alt="License: PolyForm Noncommercial" height="26"></a>
  <a href="#build-locally"><img src="https://img.shields.io/badge/macOS-27-2c3246?style=flat&amp;labelColor=1c2030" alt="macOS 27" height="26"></a>
  <a href="https://q1ngsong.github.io/Cabinet/"><img src="https://img.shields.io/badge/Website-1c2030?style=flat" alt="Website" height="26"></a>
  <a href="https://github.com/Q1ngSong/Cabinet/releases" title="Total DMG downloads across published releases, including repeat downloads and updates"><img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fq1ngsong.github.io%2FCabinet%2Fdownloads.json&amp;style=flat" alt="DMG downloads" height="26"></a>
  <a href="https://github.com/Q1ngSong/Cabinet/releases"><img src="https://img.shields.io/badge/All%20releases-1c2030?style=flat" alt="All releases" height="26"></a>
  <a href="#use"><img src="https://img.shields.io/badge/Quick%20start-1c2030?style=flat" alt="Quick start" height="26"></a>
  <a href="#support"><img src="https://img.shields.io/badge/Support-1c2030?style=flat" alt="Support Cabinet" height="26"></a>
  <a href="README.md" title="English README"><img src="https://img.shields.io/badge/English-7c3aed?style=flat" alt="English" height="26"></a>
  <a href="docs/README.zh-CN.md" title="简体中文 README"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-7c3aed?style=flat" alt="简体中文" height="26"></a>
</p>

A small menu bar utility for macOS 27. Organize your icons into rows and switch to the ones you need.

> 🎉 **[Cabinet 1.0.3 is here!](https://github.com/Q1ngSong/Cabinet/releases/tag/v1.0.3)**
> Wake without Cabinet briefly revealing every icon. Hidden rows stay in place while Cabinet checks the menu bar, including screen parameter changes after waking.

## Demo

Select a row to show only that row's icons, together with the icons you've set to remain visible.

[![Cabinet menu bar grouping: the Work row is selected, pinned icons remain visible, and mouse controls and keyboard shortcuts are shown](public/assets/images/cabinet-demo-en.png)](https://q1ngsong.github.io/Cabinet/#demo)

[Watch the menu bar demo](https://q1ngsong.github.io/Cabinet/#demo)

## Download

[GitHub Releases](https://github.com/Q1ngSong/Cabinet/releases) · macOS 27 · Apple Silicon

Open the DMG and drag Cabinet into Applications. Release builds use a fixed signing certificate and are not notarized by Apple. Source build instructions are below.

## Use

- Assign menu bar items to rows. Items outside every row keep their normal visibility.
- Left-click the single menu bar icon for the next row; right-click to open the tray.
- Choose from 20 solid menu bar icons. Offset is the default, with a colored mark in Settings and Help.
- Use Diagnostics to grant Accessibility access, check menu bar readiness and copy a diagnostic report.
- Double-click a row name to rename it. Drag between rows to move an icon, or within a row to reorder it, then apply the changes together.
- Customize global shortcuts for the tray, Settings, next row and previous row.
- In the native tray, use Tab / ↓ for the next row, Shift-Tab / ↑ for the previous row, 1–9 to select, and Esc to close.
- Choose light or dark Liquid Glass. Open the app icon in Settings for Thanks, Getting started, Changelog and Support.
- Use **Show all icons** to pause hiding. A normal quit restores visibility; input-menu recovery also runs on the next launch after an interrupted shutdown.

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

Cabinet uses the [PolyForm Noncommercial 1.0.0 license](LICENSE). Source is available for use and modification under its noncommercial terms.

The help window includes Marked under its MIT license. See [third-party notices](THIRD_PARTY_NOTICES.md).
