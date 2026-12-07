# Menu-bar features and key APIs

English · [简体中文](MENUBAR_APIS.zh-CN.md) · [Back to README](../README.md)

This reference explains APIs through Cabinet’s features, starting with **item discovery, permission, visibility control, and recovery**, then showing how user actions connect to those capabilities. General app construction, appearance, image drawing, and packaging are out of scope.

The core path is: **check Accessibility → discover items and verify ownership → derive allowlists from row configuration → request system visibility changes → recover on failure or exit.** Discovery and visibility control are separate capabilities; AX permission does not imply a ready control backend.

Reviewed on 2026-12-07; the project targets macOS 27. Source links refer to current repository files and need maintenance when lines move. This is not cross-version/device compatibility certification. “Public” denotes public SDK APIs; “Mixed” combines them with system protocols or topology lacking stability guarantees; “Private” denotes undocumented frameworks or protocols. IDs match across languages.

## Menu-item discovery and permission

This layer answers which items exist and who owns them. Reading metadata neither obtains icon pixels nor directly changes visibility.

| ID | Feature | API / protocol dependency | Classification | Implementation and review notes | Source |
| --- | --- | --- | --- | --- | --- |
| D01 | Check Accessibility permission | `AXIsProcessTrusted`, `AXIsProcessTrustedWithOptions` [A7](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) | Public | Check and prompt for Accessibility permission required by discovery. Prompting is asynchronous and does not change the current return value. Permission alone does not imply backend readiness. | [CabinetModel.swift:73](../Sources/CabinetModel.swift#L73) |
| D02 | Read menu-item metadata | `AXUIElementCreateApplication`, `CopyAttributeValue`, `CopyMultipleAttributeValues`, `AXValueGetValue` [A8](https://developer.apple.com/documentation/applicationservices/axuielement_h) | Public | Read item roles, identifiers, names, and geometry. These are element metadata, not icon pixels. Distinguish unavailable or unresponsive target processes. | [AXRead.swift:25](../Sources/Core/AXRead.swift#L25) |
| D03 | Bound traversal and verify ownership | `AXUIElementGetAttributeValueCount`, `CopyAttributeValues`, `GetPid`, `SetMessagingTimeout` [A8](https://developer.apple.com/documentation/applicationservices/axuielement_h) | Public | Traverse children within bounds and verify process ownership. AXRead currently uses a 0.15-second messaging timeout. A per-call timeout is not a total scan deadline. Do not treat timeout as an empty result. | [NativeMenuBarInventory.swift:272](../Sources/MenuBar/NativeMenuBarInventory.swift#L272) |
| D04 | Discover extras and renderer-proxied items | `AXExtrasMenuBar` (SDK: `kAXExtrasMenuBarAttribute`) [H3]; MenuBarAgent / TextInputMenuAgent tree shapes | Mixed | Read menu extras first, with renderer-node inspection where needed. The attribute is declared in a public header. Specific process names, proxy relationships, and tree shapes are implementation details requiring validation. | [NativeMenuBarInventory.swift:450](../Sources/MenuBar/NativeMenuBarInventory.swift#L450) |

## Visibility control and recovery

This layer controls visibility. Ordinary applications primarily use bundle allowlists; recognized system items use numeric mappings. The input menu has a separate notification/recovery path. Rows, always-visible membership, and allowlist calculation are Cabinet logic, not an Apple row-management API.

| ID | Feature | API / protocol dependency | Classification | Implementation and review notes | Source |
| --- | --- | --- | --- | --- | --- |
| V01 | Access the system visibility backend | `dlopen`, `NSClassFromString`, `NSSelectorFromString`; MenuBarClientCore.framework | Private target / public runtime tools | Load the private visibility backend. Public loading functions do not make the target framework public. Version and selector checks cannot guarantee a stable ABI. | [NativeMenuBarVisibility.swift:197](../Sources/MenuBar/NativeMenuBarVisibility.swift#L197) |
| V02 | Show selected/always-visible items and release restrictions | `MBAssessmentModeConfiguration`, `MBAssessmentModeAssertion`; `initWithAllowedSystemItems:allowedBundleIdentifiers:`, `activateWithConfiguration:completionHandler:`, `invalidate` | Private | Activate restrictions using allowlists and invalidate assertions during recovery. Dynamic Objective-C calls require correct ABI, block lifetime, and stale-callback handling. Failure should release restrictions rather than broaden hiding. | [NativeMenuBarVisibility.swift:199](../Sources/MenuBar/NativeMenuBarVisibility.swift#L199) |
| V03 | Control recognized system items | Numeric system-item mapping (battery…controlCenter) | Project mapping / private protocol | Map recognized system items to numeric values in the backend allowlist. Currently controlled values are 0–8; the permissive default retains 0…255. This is not an Apple public enum; do not infer unknown values. | [NativeMenuBarSystemItem.swift:3](../Sources/MenuBar/NativeMenuBarSystemItem.swift#L3) |
| V04 | Read back input-menu visibility | `CFPreferencesCopyAppValue`, `CFPreferencesAppSynchronize`; `visible` in `com.apple.TextInputMenu` | Mixed | Read back input-menu visibility to confirm changes and restoration. The read APIs are public; the system domain/key semantics have no stable public guarantee. Do not treat nil as false. | [NativeInputMenuVisibility.swift:197](../Sources/MenuBar/NativeInputMenuVisibility.swift#L197) |
| V05 | Request input-menu insertion/removal | `DistributedNotificationCenter.postNotificationName`; `com.apple.controlcenter.setting.statusItemInsert/Remove` | Mixed / undocumented notification protocol | Request input-menu insertion/removal with identifier set to TextInputMenu. Posting is not confirmation. Use only under supported conditions and read back the result. | [NativeInputMenuVisibility.swift:210](../Sources/MenuBar/NativeInputMenuVisibility.swift#L210) |
| V06 | Restore the input menu on exit or after interruption | `CFPreferencesSetAppValue`, `CFPreferencesAppSynchronize` (application-owned domain) | Public + project recovery protocol | Save the input menu’s original value before external changes; clear it after confirmed restoration. This writes the app’s own recovery domain, not the system visible key. Cover both normal exit and relaunch after interruption. | [NativeInputMenuVisibility.swift:217](../Sources/MenuBar/NativeInputMenuVisibility.swift#L217) |

## Using Cabinet: feature entry points and dependencies

These interfaces connect user actions to the core path above. System APIs and Cabinet-specific rules are distinguished so a project design is not mistaken for an OS feature.

| ID | Feature | API / protocol dependency | Classification | Implementation and review notes | Source |
| --- | --- | --- | --- | --- | --- |
| F01 | Click to switch rows or open the tray | `NSStatusBar.system.statusItem(withLength:)`, `NSStatusItem.button` [A1](https://developer.apple.com/documentation/appkit/nsstatusbar) | Public | Create Cabinet’s own menu-bar entry. Retain the status item. This API does not control other applications’ items. | [CabinetApp.swift:39](../Sources/CabinetApp.swift#L39) |
| F02 | Distinguish left/right/Control-click | `NSControl.sendAction(on:)`, `NSEvent.type / modifierFlags` | Public | Handle left/right mouse-up; Control-click also opens the tray. Act on mouse-up rather than switching rows on press. This is not global event interception. | [CabinetApp.swift:42](../Sources/CabinetApp.swift#L42) |
| F03 | Hide Cabinet’s own menu-bar entry | `NSStatusItem.isVisible` | Public | Show or hide Cabinet’s own entry according to its setting. Separate from the private backend for other items. Autosaved preferences can cause reentrant updates. | [CabinetApp.swift:97](../Sources/CabinetApp.swift#L97) |
| F04 | Global shortcuts: rows, tray, Settings | `RegisterEventHotKey`, `UnregisterEventHotKey`, `InstallEventHandler` [H4] | Public Carbon | Register specific combinations, handle conflicts/failure, and register a replacement before removing the old hotkey. No global CGEventTap is used. | [CabinetShortcuts.swift:118](../Sources/Settings/CabinetShortcuts.swift#L118) |
| F05 | Navigate and dismiss the tray | `NSResponder.keyDown(with:)`, `NSEvent.keyCode / modifierFlags / isARepeat` | Public | Handle Tab, Shift-Tab, arrows, numbers, and Escape locally. These are window events, not global hotkeys; project navigation still performs selection. | [MenuBarRowsView.swift:161](../Sources/MenuBar/MenuBarRowsView.swift#L161) |
| F06 | Next/previous row, skip hidden rows, show all | `MenuBarRowNavigator.submit` → `MenuBarService.switchRow / resetLayout` | Project logic; ultimately depends on V01–V06 | macOS provides no menu-bar-row API. Cabinet computes target rows/allowlists and serializes actions. Show all releases restrictions rather than physically moving each icon back. | [MenuBarRowNavigator.swift:16](../Sources/MenuBar/MenuBarRowNavigator.swift#L16) |
| F07 | Move and reorder items in Settings | `NSItemProvider`, `Transferable`, `UTType`, `NSDraggingDestination`, `NSDraggingInfo` | Public + project membership logic | The payload includes its source row. A move changes the draft and takes effect after Apply; it does not physically drag the system status item. Disable settling animation during prepare. | [MenuBarItemDrag.swift:8](../Sources/Settings/MenuBarItemDrag.swift#L8) |
| F08 | Identify discovered application items | `NSRunningApplication.icon`, `NSWorkspace.urlForApplication / icon(forFile:)` | Public | Use application artwork to identify ownership, not live menu-bar pixels. The current preview path does not request Screen Recording permission. | [MenuBarIconCache.swift:65](../Sources/MenuBar/MenuBarIconCache.swift#L65) |
| F09 | Identify the current input source | `TISCopyCurrentKeyboardInputSource`, `TISGetInputSourceProperty` [H1] | Public Carbon | Identify/cache by current input-source ID rather than only its host. The IconRef fallback uses NSImage(iconRef:), deprecated since macOS 11 [H2]. | [MenuBarSystemIcons.swift:125](../Sources/MenuBar/MenuBarSystemIcons.swift#L125) |

## API documentation and SDK evidence

- [A1: NSStatusBar](https://developer.apple.com/documentation/appkit/nsstatusbar)
- [A4: NSRunningApplication.icon](https://developer.apple.com/documentation/appkit/nsrunningapplication/icon)
- [A5: NSWorkspace icon APIs](https://developer.apple.com/documentation/appkit/nsworkspace)
- [A7: AXIsProcessTrustedWithOptions](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions)
- [A8: AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement_h)

These headers ship with the **macOS SDK** in Xcode or Command Line Tools; they are not files in the Cabinet repository. Their declarations and comments document parameters, properties, and deprecation information.

| Marker | Header (framework) | Purpose |
| --- | --- | --- |
| H1 | `TextInputSources.h` (Carbon / HIToolbox) | Input-source queries, property semantics, and ownership |
| H2 | `NSImage.h` (AppKit) | Deprecation declaration for `initWithIconRef:` |
| H3 | `AXAttributeConstants.h` (ApplicationServices / HIServices) | `kAXExtrasMenuBarAttribute` maps to `AXExtrasMenuBar` |
| H4 | `CarbonEvents.h` (Carbon / HIToolbox) | Global hotkey declarations, including `RegisterEventHotKey` |

To locate a header on your machine, such as `CarbonEvents.h`, install ripgrep and run:

```sh
rg --files "$(xcrun --show-sdk-path)/System/Library/Frameworks" | rg '/CarbonEvents\.h$'
```

The command prints the file’s full path in the active SDK; open that path in your editor. Replace the final filename to locate another header.

For drag/drop, see [NSDraggingDestination](https://developer.apple.com/documentation/appkit/nsdraggingdestination) and [animatesToDestination](https://developer.apple.com/documentation/appkit/nsdragginginfo/animatestodestination).
