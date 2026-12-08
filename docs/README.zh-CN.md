<p align="center">
  <img src="../public/assets/images/banner.svg" width="100%" alt="Cabinet — v1.0.3" />
</p>

<h1 align="center">屉 · Cabinet</h1>

<p align="center">给菜单栏留一点空间。</p>

<p align="center">
  <a href="../LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Noncommercial-2c3246?style=flat&amp;labelColor=1c2030" alt="许可：PolyForm Noncommercial" height="26"></a>
  <a href="#本地构建"><img src="https://img.shields.io/badge/macOS-27-2c3246?style=flat&amp;labelColor=1c2030" alt="macOS 27" height="26"></a>
  <a href="https://q1ngsong.github.io/Cabinet/"><img src="https://img.shields.io/badge/Website-1c2030?style=flat" alt="网站" height="26"></a>
  <a href="https://github.com/Q1ngSong/Cabinet/releases" title="已发布版本的 DMG 累计下载次数，包含重复下载和更新"><img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fq1ngsong.github.io%2FCabinet%2Fdownloads.json&amp;style=flat&amp;label=%E4%B8%8B%E8%BD%BD%E9%87%8F" alt="DMG 下载量" height="26"></a>
  <a href="https://github.com/Q1ngSong/Cabinet/releases"><img src="https://img.shields.io/badge/All%20releases-1c2030?style=flat" alt="所有版本" height="26"></a>
  <a href="#使用"><img src="https://img.shields.io/badge/Quick%20start-1c2030?style=flat" alt="快速上手" height="26"></a>
  <a href="#支持"><img src="https://img.shields.io/badge/Support-1c2030?style=flat" alt="支持屉" height="26"></a>
  <a href="../README.md" title="English README"><img src="https://img.shields.io/badge/English-7c3aed?style=flat" alt="English" height="26"></a>
  <a href="README.zh-CN.md" title="简体中文 README"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-7c3aed?style=flat" alt="简体中文" height="26"></a>
</p>

屉是面向 macOS 27 的轻量菜单栏工具，把图标整理成不同的行，需要时再切换。

> 🎉 **[屉 1.0.3 发布啦！](https://github.com/Q1ngSong/Cabinet/releases/tag/v1.0.3)**
> 修复唤醒后菜单栏先全部展开再隐藏的闪动。重新检查菜单栏时保留当前行的隐藏状态，也覆盖唤醒后的屏幕参数变化。

## 演示

选中哪一行，菜单栏就只显示该行的图标，以及设定的常驻图标。

[![屉菜单栏分组：选中工作行，常驻图标保持可见，并展示鼠标操作和快捷键](../public/assets/images/cabinet-demo-zh-CN.png)](https://q1ngsong.github.io/Cabinet/zh.html#demo)

[观看菜单栏操作演示](https://q1ngsong.github.io/Cabinet/zh.html#demo)

## 下载

[GitHub Releases](https://github.com/Q1ngSong/Cabinet/releases) · macOS 27 · Apple Silicon

打开 DMG，将屉拖入「应用程序」。发行版使用固定签名，尚未经过 Apple 公证。源码构建方式见下文。

## 使用

- 把图标放进不同的行；未加入任何行的项目保持原有可见性。
- 左键点击唯一的屉菜单栏图标切换下一行，右键打开托盘。
- 菜单栏设置内提供 20 款实心图标，默认「错屉」，左上角使用同一造型的彩色标识。
- 诊断页集中显示辅助功能权限、运行状态、具体失败原因，提供重新检查及复制诊断信息。
- 在设置中跨行拖动图标进行移动，同一行内拖动排序，点击「应用」统一保存。
- 快捷键页提供「打开菜单栏托盘」「打开或关闭设置」「切换到下一行」「切换到上一行」。
- 托盘采用原生图标行与浅深液态玻璃效果；Tab / ↓ 下一行，Shift-Tab / ↑ 上一行，1–9 直选，Esc 关闭。
- 设置只保留黑白液态玻璃、语言、登录启动及必要权限。
- 左上角应用图标打开「致谢、快速上手、更新日志、支持」。
- 「显示全部图标」暂停隐藏；正常退出恢复图标。输入菜单还有跨启动的恢复记录。

行名可以双击重命名，Return 确认、Esc 取消，点「应用」保存。名称跟随行排序；页面底部的使用提示可以收起并记住状态。

## 本地构建

需要包含 macOS 27 SDK 的 Xcode 或 Command Line Tools。本次使用 Swift 6.4 构建，Swift Package Manager 会下载用于应用内更新的 Sparkle。

屉使用 macOS 私有菜单栏接口，系统更新后可能需要适配。

```sh
sh scripts/build.sh
```

构建产物位于 `dist/Cabinet.app`。源码副本默认使用临时签名，不需要维护者的证书。通过诊断页前往系统设置授予辅助功能权限；无需屏幕录制权限。临时签名在重新构建后可能需要重新授权，长期安装使用时应保持签名身份一致。

使用自己的证书时，可在构建前设置 `CABINET_SIGNING_IDENTITY`。本地可选的 `Configuration/signing.json` 用于固定证书，已加入忽略列表；存在此配置时，构建会校验固定身份，不会静默退回临时签名。维护者的本机签名配置不随源码分发。

## 关键接口参考

[菜单栏核心功能与接口参考](MENUBAR_APIS.zh-CN.md) · [English](MENUBAR_APIS.md)：先介绍项目发现、权限、可见性控制与恢复，再说明行切换、托盘及快捷键所依赖的接口，供开发者学习和审核。

## 支持

欢迎通过 [GitHub Issues](https://github.com/Q1ngSong/Cabinet/issues) 报告问题、提出建议。如需支持后续开发，可点击设置窗口左上角的应用图标，打开「支持」。

## 许可

屉使用 [PolyForm Noncommercial 1.0.0](../LICENSE) 许可，可在其非商业条款范围内使用和修改源码。

帮助窗口使用 MIT 许可的 Marked，完整归属说明见[第三方致谢](../THIRD_PARTY_NOTICES.md)。
