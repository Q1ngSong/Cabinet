# 菜单栏核心功能与接口参考

[English](MENUBAR_APIS.md) · 简体中文 · [返回 README](README.zh-CN.md)

本文按 Cabinet 的功能介绍依赖接口，首先解释最核心的**项目发现、权限、可见性控制与恢复**，再介绍用户操作如何接入这些能力。通用 App 搭建、外观、图像绘制和打包细节不在本文范围内。

核心路径是：**辅助功能检查 → 发现并确认项目归属 → 按行配置计算允许集合 → 请求系统改变可见性 → 失败或退出时恢复。** 发现项目和改变可见性是两种能力；AX 权限并不意味着系统控制后端已经就绪。

核对日期：2026-12-07；项目目标为 macOS 27。源码链接对应当前仓库文件，行号随代码移动需要维护；本文不代表跨系统或设备兼容性认证。“公开”表示公开 SDK API；“混合”表示公开 API 使用未保证稳定的系统协议或拓扑；“私有”表示未公开框架或协议。两种语言的编号一一对应。

## 发现菜单栏项目与权限

这一层回答“菜单栏中有哪些项目、分别属于谁”。读取项目元数据不等于获取图标像素，也不直接改变项目的可见性。

| 编号 | 功能 | 依赖接口 / 协议 | 性质 | 实现与审核要点 | 源码入口 |
| --- | --- | --- | --- | --- | --- |
| D01 | 确认辅助功能权限 | `AXIsProcessTrusted`、`AXIsProcessTrustedWithOptions` [A7](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) | 公开 | 检查并提示辅助功能权限，为发现流程提供前提。 提示异步，不会将当前返回值变为已授权；权限具备也不代表后端就绪。 | [CabinetModel.swift:73](../Sources/CabinetModel.swift#L73) |
| D02 | 读取菜单栏项目元数据 | `AXUIElementCreateApplication`、`CopyAttributeValue`、`CopyMultipleAttributeValues`、`AXValueGetValue` [A8](https://developer.apple.com/documentation/applicationservices/axuielement_h) | 公开 | 读取项目角色、标识、名称和几何信息。 读取的是元素元数据，不是图标像素；目标进程失效或无响应要区分处理。 | [AXRead.swift:25](../Sources/Core/AXRead.swift#L25) |
| D03 | 验证项目归属与有界遍历 | `AXUIElementGetAttributeValueCount`、`CopyAttributeValues`、`GetPid`、`SetMessagingTimeout` [A8](https://developer.apple.com/documentation/applicationservices/axuielement_h) | 公开 | 有界遍历子元素并验证所属进程。 当前 AXRead 超时为 0.15 秒；单次超时不是全扫描总耗时保证。避免把超时当空结果。 | [NativeMenuBarInventory.swift:272](../Sources/MenuBar/NativeMenuBarInventory.swift#L272) |
| D04 | 发现附加菜单栏及代理项目 | `AXExtrasMenuBar`（SDK 的 `kAXExtrasMenuBarAttribute`）[H3]；MenuBarAgent / TextInputMenuAgent 树形态 | 混合 | 优先读取菜单栏附加项目，必要时检查代理渲染节点。 属性本身在公开头文件中；特定进程名、代理关系、树形态是系统实现细节，需校验而非假定。 | [NativeMenuBarInventory.swift:450](../Sources/MenuBar/NativeMenuBarInventory.swift#L450) |

## 控制图标可见性与恢复

这一层才决定哪些项目显示。普通应用主要按 bundle 允许集合处理，已识别系统项目使用数字映射；输入菜单另有通知与恢复路径。行、常驻项目与允许集合的计算属于屉的产品逻辑，不是 Apple 提供的“行管理 API”。

| 编号 | 功能 | 依赖接口 / 协议 | 性质 | 实现与审核要点 | 源码入口 |
| --- | --- | --- | --- | --- | --- |
| V01 | 接入系统可见性后端 | `dlopen`、`NSClassFromString`、`NSSelectorFromString`；MenuBarClientCore.framework | 私有目标 / 公开运行时工具 | 加载私有可见性后端。 公开的动态加载函数不使目标框架变成公开 API；版本与 selector 检查不保证 ABI 稳定。 | [NativeMenuBarVisibility.swift:197](../Sources/MenuBar/NativeMenuBarVisibility.swift#L197) |
| V02 | 显示选中行及常驻项目，撤销限制 | `MBAssessmentModeConfiguration`、`MBAssessmentModeAssertion`；`initWithAllowedSystemItems:allowedBundleIdentifiers:`、`activateWithConfiguration:completionHandler:`、`invalidate` | 私有 | 按允许集合激活限制，并在恢复时撤销 assertion。 动态 Objective-C 调用涉及 ABI、block 生命周期和迟到回调；失败应释放限制，不应扩大隐藏范围。 | [NativeMenuBarVisibility.swift:199](../Sources/MenuBar/NativeMenuBarVisibility.swift#L199) |
| V03 | 控制已识别的系统项目 | 系统项目数字映射（battery…controlCenter） | 项目映射 / 私有协议 | 把识别到的系统项目映射为后端允许集合中的数值。 当前可控值为 0–8；默认保留 0…255 的宽容集合。不是 Apple 公开枚举，不推断未知值。 | [NativeMenuBarSystemItem.swift:3](../Sources/MenuBar/NativeMenuBarSystemItem.swift#L3) |
| V04 | 确认输入菜单是否可见 | `CFPreferencesCopyAppValue`、`CFPreferencesAppSynchronize`；`com.apple.TextInputMenu` 的 `visible` | 混合 | 读回输入菜单可见性，确认修改/恢复结果。 读取函数公开，系统域与键的语义没有公开稳定保证；不可把 nil 当 false。 | [NativeInputMenuVisibility.swift:197](../Sources/MenuBar/NativeInputMenuVisibility.swift#L197) |
| V05 | 请求显示或隐藏输入菜单 | `DistributedNotificationCenter.postNotificationName`；`com.apple.controlcenter.setting.statusItemInsert/Remove` | 混合 / 未公开通知协议 | 请求系统显示或移除输入菜单，载荷 identifier 为 TextInputMenu。 发通知不等于成功；仅在当前支持条件下使用，随后读回确认。 | [NativeInputMenuVisibility.swift:210](../Sources/MenuBar/NativeInputMenuVisibility.swift#L210) |
| V06 | 退出及中断后的输入菜单恢复 | `CFPreferencesSetAppValue`、`CFPreferencesAppSynchronize`（应用自身域） | 公开 + 项目恢复协议 | 在外部修改前保存输入菜单原值，恢复确认后清除记录。 不同于写入系统 visible 键；正常退出与中断后再启动都需考虑。 | [NativeInputMenuVisibility.swift:217](../Sources/MenuBar/NativeInputMenuVisibility.swift#L217) |

## 使用屉的功能：操作入口与依赖

这些接口把用户操作接入上述核心路径。表中特别区分系统 API 和屉自己的规则，避免将一种实现方案误认为系统提供的功能。

| 编号 | 功能 | 依赖接口 / 协议 | 性质 | 实现与审核要点 | 源码入口 |
| --- | --- | --- | --- | --- | --- |
| F01 | 菜单栏点击切行与打开托盘 | `NSStatusBar.system.statusItem(withLength:)`、`NSStatusItem.button` [A1](https://developer.apple.com/documentation/appkit/nsstatusbar) | 公开 | 创建屉自己的菜单栏入口。 保留 status item；不能用它控制其他应用的图标。 | [CabinetApp.swift:39](../Sources/CabinetApp.swift#L39) |
| F02 | 区分左键、右键和 Control 点击 | `NSControl.sendAction(on:)`、`NSEvent.type / modifierFlags` | 公开 | 按钮监听左右键松开；Control 点击也打开托盘。 在 mouseUp 处理，不在按下时提前切行；不是全局事件拦截。 | [CabinetApp.swift:42](../Sources/CabinetApp.swift#L42) |
| F03 | 隐藏屉自己的菜单栏入口 | `NSStatusItem.isVisible` | 公开 | 按设置隐藏或显示屉自己的入口。 这与私有后端控制其他项目不同；注意自动保存偏好触发重入。 | [CabinetApp.swift:97](../Sources/CabinetApp.swift#L97) |
| F04 | 全局快捷键：切行、托盘、设置 | `RegisterEventHotKey`、`UnregisterEventHotKey`、`InstallEventHandler` [H4] | 公开 Carbon | 注册指定组合键；检查冲突与注册失败，先注册新键再撤销旧键，不使用全局 CGEventTap。 | [CabinetShortcuts.swift:118](../Sources/Settings/CabinetShortcuts.swift#L118) |
| F05 | 托盘内键盘切行与关闭 | `NSResponder.keyDown(with:)`、`NSEvent.keyCode / modifierFlags / isARepeat` | 公开 | 处理 Tab、Shift+Tab、方向键、数字键与 Esc；这是窗口内事件，不是全局快捷键。行选择仍由应用导航逻辑执行。 | [MenuBarRowsView.swift:161](../Sources/MenuBar/MenuBarRowsView.swift#L161) |
| F06 | 下一行、上一行、跳过隐藏行、显示全部 | `MenuBarRowNavigator.submit` → `MenuBarService.switchRow / resetLayout` | 项目逻辑，最终依赖 V01–V06 | macOS 没有“菜单栏行”接口。屉计算目标行与允许集合、排队执行；显示全部撤销限制，不是把图标逐个搬回原位。 | [MenuBarRowNavigator.swift:16](../Sources/MenuBar/MenuBarRowNavigator.swift#L16) |
| F07 | 设置页跨行移动与排序 | `NSItemProvider`、`Transferable`、`UTType`、`NSDraggingDestination`、`NSDraggingInfo` | 公开 + 项目归属逻辑 | 拖放载荷包含来源行；跨行移动修改草稿并在应用后生效，不是在系统菜单栏中物理拖动。prepare 阶段关闭系统落位动画。 | [MenuBarItemDrag.swift:8](../Sources/Settings/MenuBarItemDrag.swift#L8) |
| F08 | 让用户识别已发现的应用项目 | `NSRunningApplication.icon`、`NSWorkspace.urlForApplication / icon(forFile:)` | 公开 | 用应用图标辅助识别归属；不是菜单栏实时像素。当前预览路径不请求屏幕录制权限。 | [MenuBarIconCache.swift:65](../Sources/MenuBar/MenuBarIconCache.swift#L65) |
| F09 | 识别当前输入法，而非只显示宿主 | `TISCopyCurrentKeyboardInputSource`、`TISGetInputSourceProperty` [H1] | 公开 Carbon | 按当前输入源 ID 识别并查找图像，不能只按宿主缓存。IconRef 回退使用的 NSImage(iconRef:) 自 macOS 11 起弃用 [H2]。 | [MenuBarSystemIcons.swift:125](../Sources/MenuBar/MenuBarSystemIcons.swift#L125) |

## 接口资料与 SDK 核对

- [A1：NSStatusBar](https://developer.apple.com/documentation/appkit/nsstatusbar)
- [A4：NSRunningApplication.icon](https://developer.apple.com/documentation/appkit/nsrunningapplication/icon)
- [A5：NSWorkspace 图标接口](https://developer.apple.com/documentation/appkit/nsworkspace)
- [A7：AXIsProcessTrustedWithOptions](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions)
- [A8：AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement_h)

以下头文件随 Xcode 或 Command Line Tools 的 **macOS SDK** 提供，不属于 Cabinet 仓库。它们包含系统接口的声明和说明，可用于核对参数、属性与弃用信息。

| 标记 | 头文件（所属框架） | 用途 |
| --- | --- | --- |
| H1 | `TextInputSources.h`（Carbon / HIToolbox） | 输入源查询、属性含义与所有权 |
| H2 | `NSImage.h`（AppKit） | `initWithIconRef:` 的弃用声明 |
| H3 | `AXAttributeConstants.h`（ApplicationServices / HIServices） | `kAXExtrasMenuBarAttribute` 对应 `AXExtrasMenuBar` |
| H4 | `CarbonEvents.h`（Carbon / HIToolbox） | `RegisterEventHotKey` 等全局快捷键接口声明 |

如需在本机定位头文件，例如 `CarbonEvents.h`，安装 ripgrep 后执行：

```sh
rg --files "$(xcrun --show-sdk-path)/System/Library/Frameworks" | rg '/CarbonEvents\.h$'
```

命令会输出当前 SDK 中该文件的完整路径，再用编辑器打开即可。查找其他头文件时，替换最后的文件名。

拖放行为可参考 [NSDraggingDestination](https://developer.apple.com/documentation/appkit/nsdraggingdestination) 与 [animatesToDestination](https://developer.apple.com/documentation/appkit/nsdragginginfo/animatestodestination)。
