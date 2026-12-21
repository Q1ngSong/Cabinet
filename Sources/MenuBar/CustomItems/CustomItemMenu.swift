import AppKit
import ApplicationServices

extension CustomItemStatusButtons {
    func menu(for entry: CustomItem, running: (URL) -> CustomItemAppActions? = CustomItemAppActions.running,
              finder: (URL) -> CustomItemAppActions.Window? = FinderFolder.window) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let target = entry.resolvedURL
        menu.addItem(ShortcutCommand(L10n.text("custom.menu.open"), enabled: target != nil) { [weak self] in
            self?.onOpen?(entry)
        })
        if let target, !CustomItem.isApplication(target) {
            menu.addItem(ShortcutCommand.close(finder(target), folder: true))
        } else if let target, let app = running(target) {
            menu.addItem(ShortcutCommand.close(app.window))
            if let quit = app.quit {
                menu.addItem(ShortcutCommand(L10n.text("custom.menu.quit", app.name)) {
                    if !quit() { NSSound.beep() }
                })
            }
        }
        menu.addItem(.separator())
        menu.addItem(ShortcutCommand(L10n.text("rows.settings.customEdit")) { [weak self] in
            self?.onEdit?(entry)
        })
        return menu
    }
}

@MainActor private final class ShortcutCommand: NSMenuItem {
    private var handler: (() -> Void)?

    convenience init(_ title: String, enabled: Bool = true, handler: @escaping () -> Void) {
        self.init(title: title, action: #selector(invoke), keyEquivalent: "")
        self.handler = handler
        target = self
        isEnabled = enabled
    }

    @objc private func invoke() { handler?() }

    static func close(_ window: CustomItemAppActions.Window?, folder: Bool = false) -> ShortcutCommand {
        let label = L10n.text(folder ? "custom.menu.closeFinder" : "custom.menu.closeWindow")
        let item = ShortcutCommand(label, enabled: window != nil) {
            if window?.close() != true { NSSound.beep() }
        }
        if let title = window?.title?.split(whereSeparator: \.isNewline).first {
            item.subtitle = title.count > 40 ? String(title.prefix(39)) + "…" : String(title)
        } else if window == nil {
            if !AXIsProcessTrusted() {
                item.subtitle = L10n.text("custom.menu.needsAccess")
            } else if folder {
                item.subtitle = L10n.text("custom.menu.noFinderWindow")
            }
        }
        return item
    }
}

struct CustomItemAppActions {
    struct Window {
        let title: String?
        let close: () -> Bool
    }

    let name: String
    let window: Window?
    let quit: (() -> Bool)?

    static func running(at url: URL) -> Self? {
        guard let identifier = Bundle(url: url)?.bundleIdentifier else { return nil }
        // A second copy of the same app can have the same bundle identifier.
        let matches = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == url.path
        }
        guard matches.count == 1, let app = matches.first, app != .current else { return nil }
        let quit = { !app.isTerminated && app.terminate() }
        return Self(name: app.localizedName ?? CustomItem.displayName(url),
                    window: window(for: app), quit: identifier == "com.apple.finder" ? nil : quit)
    }

    private static func window(for app: NSRunningApplication) -> Window? {
        let pid = app.processIdentifier
        guard let original = closeButton(for: pid) else { return nil }
        return Window(title: original.title) {
            // The window may have changed while the menu was tracking.
            guard !app.isTerminated, app.processIdentifier == pid,
                  let current = closeButton(for: pid), CFEqual(current.button, original.button) else { return false }
            return AXUIElementPerformAction(original.button, kAXPressAction as CFString) == .success
        }
    }

    private static func closeButton(for pid: pid_t) -> (button: AXUIElement, title: String?)? {
        guard pid > 0, AXIsProcessTrusted() else { return nil }
        let names = [kAXFocusedWindowAttribute, kAXMainWindowAttribute]
        guard let windows = try? AXRead.attributes(AXRead.application(pid), names).get(),
              let window = AXRead.element(windows[0]) ?? AXRead.element(windows[1]) else { return nil }
        return closeButton(on: window, pid: pid)
    }

    static func closeButton(on window: AXUIElement, pid: pid_t) -> (button: AXUIElement, title: String?)? {
        var owner: pid_t = 0
        guard AXUIElementGetPid(window, &owner) == .success, owner == pid else { return nil }
        AXUIElementSetMessagingTimeout(window, AXRead.timeout)
        guard let values = try? AXRead.attributes(window, [kAXCloseButtonAttribute, kAXTitleAttribute]).get(),
              let button = AXRead.element(values[0]),
              AXUIElementGetPid(button, &owner) == .success, owner == pid else { return nil }
        AXUIElementSetMessagingTimeout(button, AXRead.timeout)
        guard AXRead.bool(AXRead.attribute(button, kAXEnabledAttribute)) == true else { return nil }
        return (button, AXRead.string(values[1]))
    }
}
